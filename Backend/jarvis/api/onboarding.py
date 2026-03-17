"""Onboarding endpoints — system checks, model listing, model pull."""

import logging
import shutil
from typing import Optional

import httpx
from fastapi import APIRouter
from fastapi.responses import StreamingResponse
from pydantic import BaseModel

from jarvis.config.settings import settings

logger = logging.getLogger("jarvis.api.onboarding")
router = APIRouter()


class PullModelRequest(BaseModel):
    name: str


@router.get("/onboarding/status")
async def onboarding_status():
    """Check system dependencies: backend, Ollama, Python, etc."""
    checks = []

    # Backend itself
    checks.append({
        "name": "Jarvis Backend",
        "status": "ok",
        "version": "2.0.0",
        "message": f"Running on {settings.host}:{settings.port}",
        "install_hint": None,
    })

    # Python
    import sys
    checks.append({
        "name": "Python",
        "status": "ok",
        "version": f"{sys.version_info.major}.{sys.version_info.minor}.{sys.version_info.micro}",
        "message": None,
        "install_hint": None,
    })

    # Ollama
    ollama_ok = False
    try:
        async with httpx.AsyncClient(timeout=5) as client:
            resp = await client.get(f"{settings.ollama_url}/api/tags")
            if resp.status_code == 200:
                models = resp.json().get("models", [])
                ollama_ok = True
                checks.append({
                    "name": "Ollama",
                    "status": "ok",
                    "version": None,
                    "message": f"{len(models)} model(s) available",
                    "install_hint": None,
                })
            else:
                checks.append({
                    "name": "Ollama",
                    "status": "error",
                    "version": None,
                    "message": f"Ollama returned HTTP {resp.status_code}",
                    "install_hint": "Install: https://ollama.com/download",
                })
    except Exception:
        checks.append({
            "name": "Ollama",
            "status": "unreachable",
            "version": None,
            "message": f"Cannot connect to Ollama at {settings.ollama_url}",
            "install_hint": "Install: https://ollama.com/download then run: ollama serve",
        })

    # MCP servers
    try:
        from jarvis.mcp.server_manager import mcp_manager
        total_tools = sum(
            len(mcp_manager.get_server(n).tools) for n in mcp_manager.server_names
            if mcp_manager.get_server(n)
        )
        checks.append({
            "name": "MCP Tool Servers",
            "status": "ok",
            "version": None,
            "message": f"{len(mcp_manager.server_names)} servers, {total_tools} tools",
            "install_hint": None,
        })
    except Exception as e:
        checks.append({
            "name": "MCP Tool Servers",
            "status": "error",
            "version": None,
            "message": str(e),
            "install_hint": None,
        })

    all_ok = all(c["status"] == "ok" for c in checks)
    return {"ready": all_ok, "checks": checks}


@router.get("/onboarding/models")
async def list_models():
    """List available Ollama models."""
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            resp = await client.get(f"{settings.ollama_url}/api/tags")
            if resp.status_code == 200:
                raw_models = resp.json().get("models", [])
                models = [
                    {"name": m.get("name", ""), "size": m.get("size", 0)}
                    for m in raw_models
                ]
                return {"models": models, "error": None}
            else:
                return {"models": [], "error": f"Ollama HTTP {resp.status_code}"}
    except Exception as e:
        return {"models": [], "error": str(e)}


@router.post("/onboarding/pull-model")
async def pull_model(req: PullModelRequest):
    """Pull an Ollama model, streaming progress as NDJSON lines."""

    async def stream_pull():
        try:
            async with httpx.AsyncClient(timeout=None) as client:
                async with client.stream(
                    "POST",
                    f"{settings.ollama_url}/api/pull",
                    json={"name": req.name, "stream": True},
                ) as resp:
                    async for line in resp.aiter_lines():
                        if line.strip():
                            yield line + "\n"
        except Exception as e:
            import json
            yield json.dumps({"error": str(e)}) + "\n"

    return StreamingResponse(stream_pull(), media_type="application/x-ndjson")
