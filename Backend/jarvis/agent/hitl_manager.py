"""HITL Manager — Human-in-the-loop approval for dangerous tool operations.

Integrates with DeepAgents' interrupt mechanism. When a dangerous tool is detected,
the agent is interrupted and an SSE event is sent to the frontend for approval.
"""

import asyncio
import logging
import uuid
from typing import Optional

from jarvis.config.constants import DANGEROUS_TOOLS

logger = logging.getLogger("jarvis.agent.hitl")

# Per-conversation SSE queues (registered by chat.py)
_queues: dict[str, asyncio.Queue] = {}

# Pending HITL approval events
_pending_events: dict[str, asyncio.Event] = {}
_pending_responses: dict[str, bool] = {}


def register_queue(conversation_id: str, queue: asyncio.Queue):
    """Register a conversation's SSE queue for HITL events."""
    _queues[conversation_id] = queue


def unregister_queue(conversation_id: str):
    """Unregister a conversation's SSE queue."""
    _queues.pop(conversation_id, None)


def is_dangerous(tool_name: str) -> bool:
    """Check if a tool requires HITL approval."""
    return tool_name in DANGEROUS_TOOLS


def get_dangerous_tool_names() -> list[str]:
    """Get the list of dangerous tool names for DeepAgents interrupt_on config."""
    return list(DANGEROUS_TOOLS)


async def request_approval(
    conversation_id: str,
    tool_name: str,
    tool_args: dict,
    tool_call_id: str,
) -> bool:
    """Request human approval for a dangerous tool call.

    Emits hitl_request SSE event and waits for user response.
    Returns True if approved, False if denied.
    """
    from jarvis.agent.streaming import SSEEvent

    queue = _queues.get(conversation_id)
    if not queue:
        logger.warning(f"No SSE queue for {conversation_id}, auto-approving")
        return True

    hitl_id = f"hitl_{uuid.uuid4().hex[:8]}"
    event = asyncio.Event()
    _pending_events[hitl_id] = event

    await queue.put(SSEEvent("hitl_request", {
        "id": hitl_id,
        "tool": tool_name,
        "tool_call_id": tool_call_id,
        "input": tool_args,
        "danger_level": "dangerous",
    }))

    logger.info(f"HITL approval requested for {tool_name} (id={hitl_id})")

    try:
        await asyncio.wait_for(event.wait(), timeout=300.0)
        approved = _pending_responses.pop(hitl_id, False)
        logger.info(f"HITL response for {hitl_id}: {'approved' if approved else 'denied'}")
        return approved
    except asyncio.TimeoutError:
        logger.warning(f"HITL timeout for {hitl_id}, denying")
        _pending_events.pop(hitl_id, None)
        _pending_responses.pop(hitl_id, None)
        return False
    finally:
        _pending_events.pop(hitl_id, None)


def respond(hitl_id: str, approved: bool) -> bool:
    """Respond to a pending HITL request. Returns True if request was found."""
    event = _pending_events.get(hitl_id)
    if not event:
        logger.warning(f"No pending HITL request for {hitl_id}")
        return False

    _pending_responses[hitl_id] = approved
    event.set()
    return True


def get_pending_hitl_ids() -> list[str]:
    """Get list of pending HITL request IDs."""
    return list(_pending_events.keys())
