"""HITL (Human-in-the-Loop) API — Approve/Deny dangerous tool calls."""

import logging
from typing import Optional
from pydantic import BaseModel
from fastapi import APIRouter, HTTPException

from jarvis.agent import hitl_manager

logger = logging.getLogger("jarvis.api.hitl")
router = APIRouter()


class HITLResponse(BaseModel):
    conversation_id: str
    tool_call_id: str
    hitl_id: str
    approved: bool
    feedback: Optional[str] = None


@router.post("/respond")
async def respond_to_hitl(req: HITLResponse):
    """Respond to a HITL approval request.

    When the agent encounters a dangerous tool call, it pauses and sends
    a hitl_request SSE event. The frontend shows an approval card.
    When the user approves or denies, this endpoint resumes execution.
    """
    try:
        found = hitl_manager.respond(req.hitl_id, req.approved)
        if not found:
            raise HTTPException(
                status_code=404,
                detail=f"No pending HITL request with id {req.hitl_id}",
            )

        return {
            "status": "approved" if req.approved else "denied",
            "conversation_id": req.conversation_id,
            "hitl_id": req.hitl_id,
        }

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"HITL response error: {e}", exc_info=True)
        raise HTTPException(status_code=500, detail=f"Failed to process HITL response: {e}")
