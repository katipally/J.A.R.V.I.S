"""JarvisOS Backend — FastAPI Application Entry Point."""

import logging
from contextlib import asynccontextmanager
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from jarvis.config.settings import settings
from jarvis.utils.logging import setup_logging
from jarvis.db import init_db, close_db


logger = setup_logging()


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Application lifecycle: startup and shutdown."""
    logger.info("🚀 JarvisOS Backend starting...")

    # 1. Initialize database (clear old data for fresh start)
    await init_db(clear_data=True)
    logger.info("✅ Database initialized (old data cleared)")

    # 2. Launch MCP servers
    from jarvis.mcp.server_manager import mcp_manager
    await mcp_manager.start_all()
    logger.info("✅ MCP servers launched")

    # 3. Initialize LangGraph checkpointer
    from jarvis.agent.checkpointing import init_checkpointer
    await init_checkpointer()
    logger.info("✅ LangGraph checkpointer ready")

    # 4. DeepAgents agent factory ready (agents cached by provider:model, reused via thread_id)
    logger.info("✅ DeepAgents agent factory available (cached per model configuration)")

    logger.info(f"🟢 JarvisOS Backend ready on {settings.host}:{settings.port}")

    yield  # Server running...

    # Shutdown
    logger.info("🔴 JarvisOS Backend shutting down...")
    from jarvis.mcp.server_manager import mcp_manager
    await mcp_manager.stop_all()
    from jarvis.agent.checkpointing import close_checkpointer
    await close_checkpointer()
    await close_db()
    logger.info("👋 Goodbye!")


app = FastAPI(
    title="JarvisOS",
    version="2.0.0",
    description="JarvisOS AI Assistant Backend — DeepAgents + LangGraph + LangChain",
    lifespan=lifespan,
)

# CORS for SwiftUI frontend
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Register API routes
from jarvis.api.health import router as health_router
from jarvis.api.conversations import router as conversations_router
from jarvis.api.chat import router as chat_router
from jarvis.api.hitl import router as hitl_router
from jarvis.api.settings import router as settings_router
from jarvis.api.onboarding import router as onboarding_router
from jarvis.api.models import router as models_router

app.include_router(health_router, tags=["Health"])
app.include_router(onboarding_router, tags=["Onboarding"])
app.include_router(conversations_router, prefix="/conversations", tags=["Conversations"])
app.include_router(chat_router, prefix="/chat", tags=["Chat"])
app.include_router(hitl_router, prefix="/hitl", tags=["HITL"])
app.include_router(settings_router, prefix="/settings", tags=["Settings"])
app.include_router(models_router, prefix="/models", tags=["Models"])
