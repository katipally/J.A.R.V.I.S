"""DeepAgents Agent Factory — Creates and caches the main Jarvis agent.

Compiles the agent ONCE per provider:model configuration and reuses across
all conversations via thread_id (LangGraph checkpointer handles isolation).
Uses LocalShellBackend for full filesystem + shell execution.
"""

import logging
import os
from typing import Optional, Union
from pathlib import Path

from deepagents import create_deep_agent
from deepagents.backends import LocalShellBackend, CompositeBackend, StoreBackend
from langchain_core.language_models import BaseChatModel
from langgraph.graph.state import CompiledStateGraph
from langgraph.store.memory import InMemoryStore

from jarvis.config.settings import settings
from jarvis.config.constants import DANGEROUS_TOOLS, THINKING_MODEL_PATTERNS
from jarvis.agent.prompts import build_system_prompt
from jarvis.agent.checkpointing import get_checkpointer
from jarvis.mcp.tool_wrapper import create_mcp_langchain_tools
from jarvis.services.provider import get_model_string, _ensure_provider_env

logger = logging.getLogger("jarvis.agent.deep_agent")

BACKEND_DIR = Path(__file__).parent.parent.parent

# Module-level singletons
_memory_store = InMemoryStore()
_agent_cache: dict[str, CompiledStateGraph] = {}
_current_directory: str = str(Path.home())


def _is_thinking_model(model_name: str) -> bool:
    """Check if a model name matches known thinking/reasoning model patterns."""
    name_lower = model_name.lower()
    return any(pattern in name_lower for pattern in THINKING_MODEL_PATTERNS)


def _create_model(
    provider: str, model: str, api_key: Optional[str] = None,
) -> Union[str, BaseChatModel]:
    """Create model — string format for standard, pre-configured instance for thinking models."""
    model_string = get_model_string(provider, model)
    _ensure_provider_env(provider, api_key)

    if _is_thinking_model(model):
        from langchain.chat_models import init_chat_model

        if provider == "ollama":
            return init_chat_model(model_string, reasoning=True)
        elif provider == "anthropic":
            return init_chat_model(
                model_string,
                thinking={"type": "enabled", "budget_tokens": 10000},
            )

    return model_string


def _get_mcp_tools() -> list:
    """Get custom MCP tools (macOS-specific, screen, git) as LangChain StructuredTools."""
    return create_mcp_langchain_tools(["macos", "screen", "git"])


def _build_interrupt_on() -> dict[str, bool]:
    """Build interrupt_on config from DANGEROUS_TOOLS constant."""
    return {tool_name: True for tool_name in DANGEROUS_TOOLS}


def _compile_agent(
    provider: str,
    model: str,
    api_key: Optional[str] = None,
    directory: Optional[str] = None,
) -> CompiledStateGraph:
    """Compile a new DeepAgents agent. Called once per model+directory configuration.
    
    Skills are loaded into the system prompt (not as separate paths) to avoid
    confusing the agent about its working directory. The DeepAgents 'skills' param
    shows paths in the agent's local context, which leaks Backend paths.
    """
    model_or_string = _create_model(provider, model, api_key)
    _ensure_provider_env(provider, api_key)

    if settings.tavily_api_key:
        os.environ.setdefault("TAVILY_API_KEY", settings.tavily_api_key)

    mcp_tools = _get_mcp_tools()
    system_prompt = build_system_prompt(directory=directory)

    memory_files = None
    agents_md = BACKEND_DIR / "AGENTS.md"
    if agents_md.exists():
        memory_files = [str(agents_md)]

    checkpointer = get_checkpointer()
    work_dir = directory or str(Path.home())

    def _build_backend(runtime):
        """CompositeBackend: LocalShellBackend (fs + execute) + StoreBackend (memory)."""
        lsb = LocalShellBackend(
            root_dir=work_dir,
            virtual_mode=True,
            timeout=120,
            max_output_bytes=1_000_000,
            inherit_env=True,
        )
        return CompositeBackend(
            default=lsb,
            routes={"/memories/": StoreBackend(runtime)},
        )

    interrupt_on = _build_interrupt_on() if checkpointer else None

    # Don't pass skills= to create_deep_agent — it embeds the skills directory
    # path in the agent's local context prompt, which confuses the agent about
    # its working directory. Skills content is loaded into system_prompt instead.
    agent = create_deep_agent(
        name="jarvis",
        model=model_or_string,
        tools=mcp_tools,
        system_prompt=system_prompt,
        memory=memory_files,
        checkpointer=checkpointer,
        store=_memory_store,
        backend=_build_backend,
        interrupt_on=interrupt_on,
        debug=settings.debug,
    )

    model_desc = model_or_string if isinstance(model_or_string, str) else f"{provider}:{model}(thinking)"
    logger.info(
        f"Jarvis agent compiled: model={model_desc}, "
        f"tools={len(mcp_tools)} MCP + built-ins, "
        f"directory={work_dir}, "
        f"checkpointer={'yes' if checkpointer else 'no'}, "
        f"hitl={'yes' if interrupt_on else 'no'}"
    )
    return agent


def get_cached_agent(
    provider: Optional[str] = None,
    model: Optional[str] = None,
    api_key: Optional[str] = None,
    directory: Optional[str] = None,
) -> CompiledStateGraph:
    """Get or compile the Jarvis agent. Cached by provider:model:directory key.

    The same compiled agent serves ALL conversations with the same model+directory.
    Thread_id isolation is handled by the LangGraph checkpointer.
    Directory is included in cache key because LocalShellBackend.root_dir
    is baked in at compile time.
    """
    global _current_directory

    p = provider or settings.default_provider
    m = model or settings.default_model
    if not p or not m:
        raise ValueError("Provider and model must be specified.")

    work_dir = directory or _current_directory
    if directory:
        _current_directory = directory

    cache_key = f"{p}:{m}:{work_dir}"

    if cache_key not in _agent_cache:
        logger.info(f"Compiling new agent for {cache_key}")
        _agent_cache[cache_key] = _compile_agent(p, m, api_key, work_dir)
    else:
        logger.debug(f"Using cached agent for {cache_key}")

    return _agent_cache[cache_key]


def invalidate_agent_cache(provider: str = None, model: str = None):
    """Invalidate cached agent(s). Call when model settings change."""
    if provider and model:
        key = f"{provider}:{model}"
        _agent_cache.pop(key, None)
        logger.info(f"Invalidated agent cache for {key}")
    else:
        _agent_cache.clear()
        logger.info("Cleared entire agent cache")


def update_working_directory(directory: str):
    """Update the working directory for future agent compilations."""
    global _current_directory
    _current_directory = directory
    _agent_cache.clear()
    logger.info(f"Working directory changed to {directory}, agent cache cleared")


def get_agent_config(conversation_id: str) -> dict:
    """Build the LangGraph config for agent invocation.

    Only includes thread_id — checkpointer is set at compile time.
    """
    return {
        "configurable": {
            "thread_id": conversation_id,
        },
    }
