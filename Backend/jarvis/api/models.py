"""Models API — GET /models/{provider} for dynamic model listing."""

import logging
from typing import Optional
from fastapi import APIRouter, HTTPException, Query
import httpx

from jarvis.config.settings import settings

logger = logging.getLogger("jarvis.api.models")
router = APIRouter()

# Anthropic models (no list API available)
ANTHROPIC_MODELS = [
    "claude-sonnet-4-20250514",
    "claude-sonnet-4-5-20250514",
    "claude-haiku-4-5-20250514",
    "claude-opus-4-20250514",
    "claude-3-5-sonnet-20241022",
    "claude-3-5-haiku-20241022",
    "claude-3-opus-20240229",
]


@router.get("/{provider}")
async def list_models(
    provider: str,
    search: Optional[str] = Query(None, description="Filter models by name"),
):
    """List available models for a provider. Fetches live from provider APIs."""
    try:
        if provider == "ollama":
            models = await _fetch_ollama_models()
        elif provider == "openai":
            models = await _fetch_openai_models()
        elif provider == "anthropic":
            models = _get_anthropic_models()
        elif provider == "google":
            models = await _fetch_google_models()
        else:
            raise HTTPException(status_code=400, detail=f"Unknown provider: {provider}")

        # Apply search filter
        if search:
            query = search.lower()
            models = [m for m in models if query in m["id"].lower() or query in m.get("name", "").lower()]

        return {"provider": provider, "models": models}

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Failed to fetch models for {provider}: {e}")
        raise HTTPException(status_code=502, detail=f"Failed to fetch models from {provider}: {str(e)}")


async def _fetch_ollama_models() -> list[dict]:
    """Fetch models from Ollama API."""
    url = f"{settings.ollama_url}/api/tags"
    async with httpx.AsyncClient(timeout=10.0) as client:
        resp = await client.get(url)
        resp.raise_for_status()
        data = resp.json()

    models = []
    for m in data.get("models", []):
        name = m.get("name", "")
        size_gb = m.get("size", 0) / (1024**3) if m.get("size") else None
        models.append({
            "id": name,
            "name": name,
            "size_gb": round(size_gb, 1) if size_gb else None,
            "parameter_size": m.get("details", {}).get("parameter_size"),
            "quantization": m.get("details", {}).get("quantization_level"),
            "family": m.get("details", {}).get("family"),
            "modified_at": m.get("modified_at"),
        })

    models.sort(key=lambda x: x.get("modified_at", ""), reverse=True)
    return models


async def _fetch_openai_models() -> list[dict]:
    """Fetch models from OpenAI API."""
    api_key = settings.openai_api_key
    if not api_key:
        raise HTTPException(status_code=400, detail="OpenAI API key not configured")

    async with httpx.AsyncClient(timeout=10.0) as client:
        resp = await client.get(
            "https://api.openai.com/v1/models",
            headers={"Authorization": f"Bearer {api_key}"},
        )
        resp.raise_for_status()
        data = resp.json()

    # Filter to chat models
    chat_prefixes = ("gpt-4", "gpt-3.5", "o1", "o3", "o4")
    models = []
    for m in data.get("data", []):
        model_id = m.get("id", "")
        if any(model_id.startswith(p) for p in chat_prefixes):
            models.append({
                "id": model_id,
                "name": model_id,
                "owned_by": m.get("owned_by"),
            })

    models.sort(key=lambda x: x["id"])
    return models


def _get_anthropic_models() -> list[dict]:
    """Return known Anthropic models (no list API)."""
    return [{"id": m, "name": m} for m in ANTHROPIC_MODELS]


async def _fetch_google_models() -> list[dict]:
    """Fetch models from Google Generative AI API."""
    api_key = settings.google_api_key
    if not api_key:
        raise HTTPException(status_code=400, detail="Google API key not configured")

    async with httpx.AsyncClient(timeout=10.0) as client:
        resp = await client.get(
            f"https://generativelanguage.googleapis.com/v1beta/models?key={api_key}",
        )
        resp.raise_for_status()
        data = resp.json()

    models = []
    for m in data.get("models", []):
        name = m.get("name", "").replace("models/", "")
        if "generateContent" in m.get("supportedGenerationMethods", []):
            models.append({
                "id": name,
                "name": m.get("displayName", name),
                "description": m.get("description", ""),
                "input_token_limit": m.get("inputTokenLimit"),
                "output_token_limit": m.get("outputTokenLimit"),
            })

    models.sort(key=lambda x: x["id"])
    return models
