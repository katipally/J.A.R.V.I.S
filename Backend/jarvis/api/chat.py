"""Chat API — POST /chat/send + GET /chat/events/{conversation_id} (SSE)."""

import asyncio
import json
import uuid
import time
import logging
from typing import Optional
from pydantic import BaseModel
from fastapi import APIRouter, HTTPException, Request
from sse_starlette.sse import EventSourceResponse, ServerSentEvent

from jarvis.services.conversation import conversation_service
from jarvis.agent.streaming import stream_agent_events, SSEEvent
from jarvis.agent import hitl_manager

logger = logging.getLogger("jarvis.api.chat")
router = APIRouter()

# Active streaming sessions: conversation_id -> asyncio.Queue
_active_streams: dict[str, asyncio.Queue] = {}
# Track background tasks to prevent GC and enable cleanup
_active_tasks: dict[str, asyncio.Task] = {}


class ChatSendRequest(BaseModel):
    conversation_id: str
    message: str
    directory: Optional[str] = None
    model_provider: Optional[str] = None
    model_name: Optional[str] = None
    api_key: Optional[str] = None
    file_references: Optional[list[str]] = None


class ChatSendResponse(BaseModel):
    conversation_id: str
    message_id: str
    status: str


@router.post("/send")
async def send_message(req: ChatSendRequest):
    """Send a chat message — triggers DeepAgents execution in background."""
    conv = await conversation_service.get(req.conversation_id)
    if not conv:
        raise HTTPException(status_code=404, detail="Conversation not found")

    if not req.model_provider or not req.model_name:
        raise HTTPException(
            status_code=400,
            detail="model_provider and model_name are required. Select a model before chatting."
        )

    directory = req.directory or conv.directory

    user_msg = await conversation_service.add_message(
        conversation_id=req.conversation_id,
        role="user",
        content=req.message,
    )

    # Update conversation metadata (provider, model, directory) if changed
    await conversation_service.update_metadata(
        conversation_id=req.conversation_id,
        model_provider=req.model_provider,
        model_name=req.model_name,
        directory=directory,
    )

    queue: asyncio.Queue = asyncio.Queue()
    _active_streams[req.conversation_id] = queue
    hitl_manager.register_queue(req.conversation_id, queue)

    task = asyncio.create_task(
        _run_agent_stream(
            conversation_id=req.conversation_id,
            message=req.message,
            directory=directory,
            queue=queue,
            model_provider=req.model_provider,
            model_name=req.model_name,
            api_key=req.api_key,
        )
    )
    _active_tasks[req.conversation_id] = task
    task.add_done_callback(lambda t: _active_tasks.pop(req.conversation_id, None))

    return ChatSendResponse(
        conversation_id=req.conversation_id,
        message_id=user_msg.id,
        status="streaming",
    )


@router.get("/events/{conversation_id}")
async def stream_events(conversation_id: str, request: Request):
    """SSE endpoint — streams agent execution events in real-time."""
    logger.info(f"SSE GET /chat/events/{conversation_id} — active streams: {list(_active_streams.keys())}")
    queue = _active_streams.get(conversation_id)
    if not queue:
        logger.warning(f"No active stream for {conversation_id}")
        raise HTTPException(status_code=404, detail="No active stream for this conversation")

    logger.info(f"SSE stream connected for {conversation_id}, queue size: {queue.qsize()}")

    async def event_generator():
        event_count = 0
        try:
            while True:
                if await request.is_disconnected():
                    logger.info(f"SSE client disconnected for {conversation_id}")
                    break
                try:
                    event = await asyncio.wait_for(queue.get(), timeout=30.0)
                    if event is None:
                        logger.info(f"SSE stream done for {conversation_id} (None sentinel) — sent {event_count} events")
                        break
                    event_count += 1
                    logger.debug(f"SSE event #{event_count} for {conversation_id}: {event.event}")
                    yield ServerSentEvent(
                        data=json.dumps(event.data, default=str),
                        event=event.event,
                    )
                except asyncio.TimeoutError:
                    logger.debug(f"SSE heartbeat for {conversation_id}")
                    yield ServerSentEvent(
                        data=json.dumps({"ts": time.time()}),
                        event="heartbeat",
                    )
        finally:
            _active_streams.pop(conversation_id, None)

    return EventSourceResponse(event_generator())


@router.post("/stop/{conversation_id}")
async def stop_stream(conversation_id: str):
    """Stop an active streaming session."""
    queue = _active_streams.get(conversation_id)
    if queue:
        await queue.put(None)
        _active_streams.pop(conversation_id, None)
    task = _active_tasks.pop(conversation_id, None)
    if task and not task.done():
        task.cancel()
        return {"status": "stopped"}
    return {"status": "no_active_stream" if not queue else "stopped"}


@router.get("/test-sse")
async def test_sse(request: Request):
    """Test SSE endpoint — sends 5 fake events then done. No auth, no agent."""
    logger.info("🧪 Test SSE endpoint hit!")

    async def gen():
        for i in range(5):
            if await request.is_disconnected():
                break
            yield ServerSentEvent(
                data=json.dumps(SSEEvent("token", {
                    "content": f"Test token {i+1}",
                    "source": "test",
                    "turn": 0,
                }).data),
                event="token",
            )
            await asyncio.sleep(0.3)
        yield ServerSentEvent(
            data=json.dumps(SSEEvent("done", {
                "message_id": "test",
                "duration_ms": 1500,
                "tool_call_count": 0,
            }).data),
            event="done",
        )
        logger.info("🧪 Test SSE stream complete")

    return EventSourceResponse(gen())


async def _run_agent_stream(
    conversation_id: str,
    message: str,
    directory: Optional[str],
    queue: asyncio.Queue,
    model_provider: Optional[str] = None,
    model_name: Optional[str] = None,
    api_key: Optional[str] = None,
):
    """Run the DeepAgents agent and push SSE events to the queue.

    Uses cached agent (compiled once per provider:model) and checkpointer
    (conversation state stored by thread_id — no manual history rebuild).
    """
    start_time = time.time()
    full_response = ""
    thinking_content = ""
    tool_calls_data = []
    timeline_items = []

    try:
        from jarvis.agent.deep_agent import get_cached_agent, get_agent_config
        from langchain_core.messages import HumanMessage

        # Send immediate status so frontend knows we're working
        await queue.put(SSEEvent("status", {
            "message": "Initializing agent…",
            "provider": model_provider,
            "model": model_name,
        }))

        # Get cached agent (compiles once per provider:model, reused across conversations)
        agent = get_cached_agent(
            provider=model_provider,
            model=model_name,
            api_key=api_key,
            directory=directory,
        )

        # Checkpointer stores full state per thread_id — only send the new message
        input_state = {
            "messages": [HumanMessage(content=message)],
        }

        config = get_agent_config(conversation_id)

        # Stream events from DeepAgents
        async for sse_event in stream_agent_events(agent, input_state, config, conversation_id):
            await queue.put(sse_event)

            # Accumulate for saving
            if sse_event.event == "token":
                full_response += sse_event.data.get("content", "")
            elif sse_event.event == "thinking":
                thinking_content += sse_event.data.get("content", "")
            elif sse_event.event in ("tool_call_start", "tool_call_end"):
                tool_calls_data.append({"event": sse_event.event, **sse_event.data})
            timeline_items.append({"event": sse_event.event, **sse_event.data})

    except Exception as e:
        logger.error(f"Agent stream error: {e}", exc_info=True)
        await queue.put(SSEEvent("error", {"message": str(e), "source": "jarvis"}))
    finally:
        await queue.put(None)
        hitl_manager.unregister_queue(conversation_id)

        duration_ms = int((time.time() - start_time) * 1000)
        try:
            await conversation_service.add_message(
                conversation_id=conversation_id,
                role="assistant",
                content=full_response or None,
                thinking_content=thinking_content or None,
                tool_calls_json=json.dumps(tool_calls_data) if tool_calls_data else None,
                timeline_items_json=json.dumps(timeline_items) if timeline_items else None,
                response_time_ms=duration_ms,
                model=model_name,
            )
        except Exception as e:
            logger.error(f"Failed to save assistant message: {e}")
