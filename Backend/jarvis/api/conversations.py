"""Conversations CRUD API."""

import json
import logging
from typing import Optional
from datetime import datetime, timezone
from pydantic import BaseModel
from fastapi import APIRouter, HTTPException

from jarvis.services.conversation import conversation_service

logger = logging.getLogger("jarvis.api.conversations")
router = APIRouter()


def _iso(dt) -> Optional[str]:
    """Convert a datetime to ISO8601 string. Returns None for None input."""
    if dt is None:
        return None
    if isinstance(dt, str):
        return dt
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.isoformat()


class CreateConversationRequest(BaseModel):
    title: Optional[str] = None
    directory: Optional[str] = None
    model_provider: Optional[str] = None
    model_name: Optional[str] = None


class UpdateConversationRequest(BaseModel):
    title: Optional[str] = None
    directory: Optional[str] = None
    is_pinned: Optional[bool] = None
    is_archived: Optional[bool] = None


class ConversationResponse(BaseModel):
    id: str
    title: Optional[str]
    directory: Optional[str]
    model_provider: Optional[str]
    model_name: Optional[str]
    is_pinned: bool
    is_archived: bool
    created_at: str
    updated_at: str
    message_count: int = 0

    class Config:
        from_attributes = True


@router.get("/")
async def list_conversations(limit: int = 50, offset: int = 0):
    """List all conversations, ordered by most recent."""
    rows = await conversation_service.list_all(limit=limit, offset=offset)
    return [
        {
            "id": c.id,
            "title": c.title or "New Conversation",
            "directory": c.directory,
            "model_provider": c.model_provider,
            "model_name": c.model_name,
            "is_pinned": c.is_pinned,
            "is_archived": c.is_archived,
            "created_at": _iso(c.created_at),
            "updated_at": _iso(c.updated_at),
            "message_count": msg_count,
        }
        for c, msg_count in rows
    ]


@router.post("/")
async def create_conversation(req: CreateConversationRequest):
    """Create a new conversation with optional directory."""
    conv = await conversation_service.create(
        title=req.title,
        directory=req.directory,
        model_provider=req.model_provider,
        model_name=req.model_name,
    )
    return {
        "id": conv.id,
        "title": conv.title or "New Conversation",
        "directory": conv.directory,
        "model_provider": conv.model_provider,
        "model_name": conv.model_name,
        "is_pinned": conv.is_pinned,
        "is_archived": conv.is_archived,
        "created_at": _iso(conv.created_at),
        "updated_at": _iso(conv.updated_at),
    }


@router.get("/{conversation_id}")
async def get_conversation(conversation_id: str):
    """Get a conversation with its messages."""
    conv = await conversation_service.get(conversation_id)
    if not conv:
        raise HTTPException(status_code=404, detail="Conversation not found")

    messages = []
    if conv.messages:
        for m in conv.messages:
            # Parse tool_calls_json string into array
            tool_calls = None
            if m.tool_calls_json:
                try:
                    raw = json.loads(m.tool_calls_json)
                    # Convert streaming format to persisted format
                    tool_calls = []
                    tc_map = {}
                    for item in raw:
                        evt = item.get("event", "")
                        tc_id = item.get("id", "")
                        if evt == "tool_call_start":
                            tc_map[tc_id] = {
                                "id": tc_id,
                                "tool_name": item.get("tool", "unknown"),
                                "tool_input": json.dumps(item.get("input", {})),
                                "tool_output": None,
                                "status": "running",
                            }
                        elif evt == "tool_call_end" and tc_id in tc_map:
                            tc_map[tc_id]["tool_output"] = item.get("output_summary", "")
                            tc_map[tc_id]["status"] = item.get("status", "completed")
                            tc_map[tc_id]["duration_seconds"] = (item.get("duration_ms", 0) or 0) / 1000.0
                    tool_calls = list(tc_map.values()) if tc_map else None
                except (json.JSONDecodeError, TypeError):
                    tool_calls = None

            # Parse timeline_items_json string into array
            timeline_items = None
            if m.timeline_items_json:
                try:
                    timeline_items = json.loads(m.timeline_items_json)
                except (json.JSONDecodeError, TypeError):
                    timeline_items = None

            messages.append({
                "id": m.id,
                "conversation_id": conv.id,
                "role": m.role,
                "content": m.content or "",
                "thinking_content": m.thinking_content,
                "tool_calls": tool_calls,
                "timeline_items": timeline_items,
                "token_count": m.token_count,
                "response_time_ms": m.response_time_ms,
                "model": m.model,
                "parent_message_id": getattr(m, "parent_message_id", None),
                "siblings_count": getattr(m, "siblings_count", 1),
                "sibling_index": getattr(m, "sibling_index", 0),
                "was_stopped": False,
                "created_at": _iso(m.created_at),
            })

    return {
        "id": conv.id,
        "title": conv.title or "New Conversation",
        "directory": conv.directory,
        "model_provider": conv.model_provider,
        "model_name": conv.model_name,
        "is_pinned": conv.is_pinned,
        "is_archived": conv.is_archived,
        "created_at": _iso(conv.created_at),
        "updated_at": _iso(conv.updated_at),
        "messages": messages,
    }


@router.put("/{conversation_id}")
async def update_conversation(conversation_id: str, req: UpdateConversationRequest):
    """Update conversation properties."""
    updates = {k: v for k, v in req.model_dump().items() if v is not None}
    if not updates:
        raise HTTPException(status_code=400, detail="No updates provided")

    conv = await conversation_service.update(conversation_id, **updates)
    if not conv:
        raise HTTPException(status_code=404, detail="Conversation not found")

    return {"id": conv.id, "title": conv.title, "updated_at": _iso(conv.updated_at)}


@router.delete("/{conversation_id}")
async def delete_conversation(conversation_id: str):
    """Delete a conversation and all its messages."""
    deleted = await conversation_service.delete(conversation_id)
    if not deleted:
        raise HTTPException(status_code=404, detail="Conversation not found")
    return {"deleted": True}


@router.post("/{conversation_id}/generate-title")
async def generate_title(conversation_id: str):
    """AI-generate a title based on conversation content."""
    conv = await conversation_service.get(conversation_id)
    if not conv:
        raise HTTPException(status_code=404, detail="Conversation not found")

    # Get first few messages to generate title
    messages = await conversation_service.get_messages(conversation_id, limit=5)
    if not messages:
        return {"title": "New Conversation"}

    content_preview = " ".join(
        m.content[:200] for m in messages if m.content and m.role == "user"
    )[:500]

    if not content_preview:
        return {"title": "New Conversation"}

    # Use LLM to generate title — read provider/model from conversation
    try:
        from jarvis.services.provider import generate_title_from_content
        title = await generate_title_from_content(
            content_preview=content_preview,
            provider=conv.model_provider,
            model=conv.model_name,
        )
        await conversation_service.update(conversation_id, title=title)
        return {"title": title}
    except Exception as e:
        logger.error(f"Title generation failed: {e}")
        title = content_preview[:50].strip() + "..."
        await conversation_service.update(conversation_id, title=title)
        return {"title": title}
