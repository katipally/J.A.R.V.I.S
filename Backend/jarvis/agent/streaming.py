"""SSE Event Streaming — Converts DeepAgents/LangGraph v2 stream events to SSE format.

Uses agent.astream() with stream_mode=["messages","updates","custom"], subgraphs=True,
version="v2" for full agent execution with tool calls and subagent visibility.

v2 StreamPart format: {"type": "messages"|"updates"|"custom", "ns": tuple, "data": payload}
"""

import json
import time
import uuid
import logging
from datetime import datetime, timezone
from typing import AsyncIterator, Any

from langchain_core.messages import AIMessageChunk, ToolMessage, AIMessage

logger = logging.getLogger("jarvis.agent.streaming")


class SSEEvent:
    """A Server-Sent Event with mandatory timestamp and sequence number."""

    _seq_counter = 0

    def __init__(self, event: str, data: dict):
        self.event = event
        SSEEvent._seq_counter += 1
        data.setdefault("ts", datetime.now(timezone.utc).isoformat(timespec="milliseconds"))
        data.setdefault("seq", SSEEvent._seq_counter)
        self.data = data

    def encode(self) -> str:
        """Encode as SSE wire format."""
        data_str = json.dumps(self.data, default=str)
        return f"event: {self.event}\ndata: {data_str}\n\n"

    @classmethod
    def reset_sequence(cls):
        """Reset sequence counter (call at start of each stream)."""
        cls._seq_counter = 0


def _extract_thinking(chunk) -> str | None:
    """Extract thinking/reasoning content from any provider's chunk."""
    kwargs = getattr(chunk, "additional_kwargs", {}) or {}
    if thinking := kwargs.get("reasoning_content"):
        return thinking
    if thinking := kwargs.get("thinking"):
        return thinking
    return None


def _extract_namespace_info(ns: tuple | list) -> dict:
    """Extract source agent info from LangGraph v2 namespace."""
    if not ns:
        return {"source": "jarvis", "subagent_id": None}

    ns_str = ":".join(str(s) for s in ns)
    subagent_id = None
    for part in ns:
        if isinstance(part, str) and part.startswith("tools:"):
            subagent_id = part.split(":", 1)[1] if ":" in part else part
            break

    return {"source": ns_str, "subagent_id": subagent_id}


async def stream_agent_events(
    agent,
    input_state: dict,
    config: dict,
    conversation_id: str,
) -> AsyncIterator["SSEEvent"]:
    """Stream DeepAgents execution as SSE events using v2 astream().

    Uses stream_mode=["messages","updates","custom"] with subgraphs=True to get:
    - messages: LLM token streaming (thinking + response text)
    - updates: Node completions (detect tool calls, tool results, state changes)
    - custom: Custom events from middleware (planning, etc.)
    """
    SSEEvent.reset_sequence()
    start_time = time.time()
    message_id = str(uuid.uuid4())
    tool_call_count = 0
    turn = 0
    total_tokens = 0

    # Track active subagents and tool timing
    active_subagents: dict[str, float] = {}
    tool_start_times: dict[str, float] = {}
    seen_tool_calls: set[str] = set()
    # Buffer tool call args from streaming chunks
    tool_call_args_buffer: dict[str, str] = {}

    try:
        async for chunk in agent.astream(
            input_state,
            config=config,
            stream_mode=["messages", "updates", "custom"],
            subgraphs=True,
            version="v2",
        ):
            # v2 StreamPart: {"type": str, "ns": tuple, "data": Any}
            chunk_type = chunk.get("type", "")
            ns = chunk.get("ns", ())
            data = chunk.get("data")

            ns_info = _extract_namespace_info(ns)
            source = ns_info["source"]
            subagent_id = ns_info["subagent_id"]

            # Track subagent lifecycle
            if subagent_id and subagent_id not in active_subagents:
                active_subagents[subagent_id] = time.time()
                yield SSEEvent("subagent_start", {
                    "subagent_id": subagent_id,
                    "agent_type": "subagent",
                    "task": "",
                    "source": source,
                })

            # --- MESSAGES: LLM token streaming ---
            if chunk_type == "messages":
                # data is a tuple: (message_chunk, metadata_dict)
                if isinstance(data, (list, tuple)) and len(data) >= 2:
                    msg_chunk, _metadata = data[0], data[1]
                elif isinstance(data, (list, tuple)) and len(data) == 1:
                    msg_chunk = data[0]
                else:
                    msg_chunk = data

                if isinstance(msg_chunk, AIMessageChunk):
                    # Check for thinking/reasoning content
                    thinking = _extract_thinking(msg_chunk)
                    if thinking:
                        yield SSEEvent("thinking", {
                            "content": thinking,
                            "source": source,
                            "turn": turn,
                        })

                    # Check for response text content
                    content = getattr(msg_chunk, "content", "")
                    if isinstance(content, str) and content:
                        total_tokens += 1
                        yield SSEEvent("token", {
                            "content": content,
                            "source": source,
                            "turn": turn,
                        })
                    elif isinstance(content, list):
                        for block in content:
                            if isinstance(block, dict):
                                if block.get("type") == "text" and block.get("text"):
                                    total_tokens += 1
                                    yield SSEEvent("token", {
                                        "content": block["text"],
                                        "source": source,
                                        "turn": turn,
                                    })
                                elif block.get("type") == "thinking" and block.get("thinking"):
                                    yield SSEEvent("thinking", {
                                        "content": block["thinking"],
                                        "source": source,
                                        "turn": turn,
                                    })

                    # Detect tool calls from streaming chunks
                    if hasattr(msg_chunk, "tool_call_chunks") and msg_chunk.tool_call_chunks:
                        for tc_chunk in msg_chunk.tool_call_chunks:
                            tc_id = tc_chunk.get("id") or tc_chunk.get("index", "")
                            tc_name = tc_chunk.get("name", "")
                            tc_args = tc_chunk.get("args", "")

                            # Buffer args for this tool call
                            if tc_id and tc_args:
                                tool_call_args_buffer[tc_id] = tool_call_args_buffer.get(tc_id, "") + tc_args

                            if tc_id and tc_name and tc_id not in seen_tool_calls:
                                seen_tool_calls.add(tc_id)
                                tool_call_count += 1
                                tool_start_times[tc_id] = time.time()
                                yield SSEEvent("tool_call_start", {
                                    "id": tc_id,
                                    "tool": tc_name,
                                    "input": {},
                                    "source": source,
                                })

            # --- UPDATES: Node state changes (tool calls, results, agent turns) ---
            elif chunk_type == "updates":
                if not isinstance(data, dict):
                    continue

                for node_name, node_output in data.items():
                    if node_name in ("model", "agent"):
                        turn += 1

                    messages = []
                    if isinstance(node_output, dict):
                        raw = node_output.get("messages", [])
                        if hasattr(raw, "value"):
                            raw = raw.value
                        if isinstance(raw, list):
                            messages = raw
                    elif isinstance(node_output, list):
                        messages = node_output

                    for msg in messages:
                        if isinstance(msg, AIMessage) and hasattr(msg, "tool_calls") and msg.tool_calls:
                            for tc in msg.tool_calls:
                                tc_id = tc.get("id", f"tc_{tool_call_count + 1}")
                                tc_name = tc.get("name", "unknown")
                                tc_args = tc.get("args", {})
                                if tc_id not in seen_tool_calls:
                                    seen_tool_calls.add(tc_id)
                                    tool_call_count += 1
                                    tool_start_times[tc_id] = time.time()
                                    yield SSEEvent("tool_call_start", {
                                        "id": tc_id,
                                        "tool": tc_name,
                                        "input": _summarize_input(tc_args),
                                        "source": source,
                                    })

                        elif isinstance(msg, ToolMessage):
                            tc_id = getattr(msg, "tool_call_id", "") or ""
                            tc_name = getattr(msg, "name", "unknown")
                            content = getattr(msg, "content", "")
                            status = getattr(msg, "status", "success")
                            if status == "error" or (isinstance(content, str) and content.startswith("Error")):
                                status = "error"
                            else:
                                status = "success"

                            tc_dur = 0
                            if tc_id in tool_start_times:
                                tc_dur = int((time.time() - tool_start_times.pop(tc_id)) * 1000)

                            if tc_name == "task" and subagent_id and subagent_id in active_subagents:
                                sa_dur = int((time.time() - active_subagents.pop(subagent_id)) * 1000)
                                yield SSEEvent("subagent_end", {
                                    "subagent_id": subagent_id,
                                    "agent_type": "subagent",
                                    "result_summary": _summarize_output(str(content)),
                                    "duration_ms": sa_dur,
                                    "source": source,
                                })
                            else:
                                yield SSEEvent("tool_call_end", {
                                    "id": tc_id,
                                    "tool": tc_name,
                                    "output_summary": _summarize_output(str(content)),
                                    "status": status,
                                    "duration_ms": tc_dur,
                                    "source": source,
                                })

            # --- CUSTOM: Events from middleware (planning, todos, etc.) ---
            elif chunk_type == "custom":
                if isinstance(data, dict):
                    custom_type = data.get("type", "")
                    if "plan" in custom_type.lower() or "todo" in custom_type.lower():
                        yield SSEEvent("plan_update", {
                            "plan": data,
                            "source": source,
                        })
                    else:
                        yield SSEEvent("custom", {
                            "data": data,
                            "source": source,
                        })

        # Close any remaining subagents
        for sa_id, sa_start in active_subagents.items():
            sa_dur = int((time.time() - sa_start) * 1000)
            yield SSEEvent("subagent_end", {
                "subagent_id": sa_id,
                "agent_type": "subagent",
                "result_summary": "completed",
                "duration_ms": sa_dur,
                "source": "jarvis",
            })

        duration_ms = int((time.time() - start_time) * 1000)
        yield SSEEvent("done", {
            "message_id": message_id,
            "duration_ms": duration_ms,
            "tool_call_count": tool_call_count,
            "token_count": total_tokens,
        })

    except Exception as e:
        logger.error(f"Streaming error: {e}", exc_info=True)
        yield SSEEvent("error", {
            "message": str(e),
            "source": "jarvis",
        })


def _summarize_input(input_data: Any, max_len: int = 200) -> dict:
    """Summarize tool input for the client."""
    if isinstance(input_data, dict):
        summary = {}
        for k, v in input_data.items():
            v_str = str(v)
            summary[k] = v_str[:max_len] + "..." if len(v_str) > max_len else v_str
        return summary
    return {"input": str(input_data)[:max_len]}


def _summarize_output(output: str, max_len: int = 300) -> str:
    """Summarize tool output for the client."""
    if len(output) > max_len:
        return output[:max_len] + "..."
    return output
