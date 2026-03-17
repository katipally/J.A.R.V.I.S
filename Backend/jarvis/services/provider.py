"""LangChain LLM Provider Utilities — Model string + lightweight title generation."""

import logging
import os
from typing import Optional
from jarvis.config.settings import settings

logger = logging.getLogger("jarvis.provider")


def get_model_string(provider: Optional[str] = None, model: Optional[str] = None) -> str:
    """Get a 'provider:model' string for DeepAgents / init_chat_model compatibility."""
    p = provider or settings.default_provider
    m = model or settings.default_model
    if not p or not m:
        raise ValueError("Provider and model must be specified.")
    return f"{p}:{m}"


def _ensure_ollama_env():
    """Set OLLAMA_HOST env so ChatOllama picks up the custom URL."""
    if settings.ollama_url and settings.ollama_url != "http://localhost:11434":
        os.environ.setdefault("OLLAMA_HOST", settings.ollama_url)


def _ensure_provider_env(provider: Optional[str] = None, api_key: Optional[str] = None):
    """Set provider-specific env vars that init_chat_model reads."""
    _ensure_ollama_env()
    if provider == "openai" and (api_key or settings.openai_api_key):
        os.environ.setdefault("OPENAI_API_KEY", api_key or settings.openai_api_key)
    elif provider == "anthropic" and (api_key or settings.anthropic_api_key):
        os.environ.setdefault("ANTHROPIC_API_KEY", api_key or settings.anthropic_api_key)
    elif provider == "google" and (api_key or settings.google_api_key):
        os.environ.setdefault("GOOGLE_API_KEY", api_key or settings.google_api_key)


async def generate_title_from_content(
    content_preview: str,
    provider: Optional[str] = None,
    model: Optional[str] = None,
    api_key: Optional[str] = None,
) -> str:
    """Generate a conversation title using a lightweight LLM call.

    Falls back through: explicit args → settings defaults → text truncation.
    """
    # Resolve provider/model with fallbacks
    p = provider or settings.default_provider
    m = model or settings.default_model

    if not p or not m:
        logger.warning("Title generation skipped: no provider/model configured")
        return content_preview[:50].strip() + "..."

    try:
        from langchain.chat_models import init_chat_model
        from langchain_core.messages import HumanMessage

        model_str = get_model_string(p, m)
        _ensure_provider_env(p, api_key)

        llm = init_chat_model(model_str)
        response = await llm.ainvoke([
            HumanMessage(
                content=(
                    "Generate a concise title (3-6 words, no quotes) for a conversation about: "
                    + content_preview
                )
            )
        ])
        title = response.content.strip().strip('"').strip("'")[:100]
        return title if title else content_preview[:50].strip() + "..."
    except Exception as e:
        logger.warning(f"Title generation via LLM failed: {e}")
        return content_preview[:50].strip() + "..."
