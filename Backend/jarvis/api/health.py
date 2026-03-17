"""Health check endpoint."""

import logging
from fastapi import APIRouter

from jarvis.config.settings import settings

logger = logging.getLogger("jarvis.api.health")
router = APIRouter()


@router.get("/health")
async def health_check():
    """Check backend health: database, MCP servers, agent readiness."""
    status = {"status": "ok", "checks": {}}

    # Check database
    try:
        from jarvis.db import get_session
        async with get_session() as session:
            from sqlalchemy import text
            await session.execute(text("SELECT 1"))
        status["checks"]["database"] = "ok"
    except Exception as e:
        status["checks"]["database"] = f"error: {e}"
        status["status"] = "degraded"

    # Check MCP servers
    try:
        from jarvis.mcp.server_manager import mcp_manager
        mcp_status = {}
        for name in mcp_manager.server_names:
            server = mcp_manager.get_server(name)
            mcp_status[name] = f"ok ({len(server.tools)} tools)" if server else "not running"
        status["checks"]["mcp_servers"] = mcp_status
    except Exception as e:
        status["checks"]["mcp_servers"] = f"error: {e}"
        status["status"] = "degraded"

    # Check DeepAgents readiness
    try:
        from jarvis.agent.deep_agent import get_cached_agent
        status["checks"]["agent"] = "ok (DeepAgents factory ready)"
    except Exception as e:
        status["checks"]["agent"] = f"error: {e}"
        status["status"] = "degraded"

    # Check checkpointer
    try:
        from jarvis.agent.checkpointing import get_checkpointer
        cp = get_checkpointer()
        status["checks"]["checkpointer"] = "ok" if cp else "not initialized"
    except Exception as e:
        status["checks"]["checkpointer"] = f"error: {e}"

    status["version"] = "2.0.0"
    status["engine"] = "DeepAgents + LangGraph + LangChain"

    return status
