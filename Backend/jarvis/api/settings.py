"""Settings API — Model provider and API key configuration."""

import logging
from typing import Optional
from pydantic import BaseModel
from fastapi import APIRouter

from jarvis.db import get_session
from jarvis.db.models import Settings

logger = logging.getLogger("jarvis.api.settings")
router = APIRouter()


class SettingsResponse(BaseModel):
    model_provider: Optional[str] = None
    model_name: Optional[str] = None
    api_key_set: bool = False  # Don't expose actual key
    ollama_url: Optional[str] = None


class UpdateSettingsRequest(BaseModel):
    model_provider: Optional[str] = None
    model_name: Optional[str] = None
    api_key: Optional[str] = None
    ollama_url: Optional[str] = None


async def _get_setting(key: str) -> Optional[str]:
    """Get a setting value from the database."""
    from sqlalchemy import select
    async with get_session() as session:
        result = await session.execute(
            select(Settings).where(Settings.key == key)
        )
        setting = result.scalar_one_or_none()
        return setting.value if setting else None


async def _set_setting(key: str, value: str):
    """Set a setting value in the database."""
    from sqlalchemy import select
    from datetime import datetime, timezone
    async with get_session() as session:
        result = await session.execute(
            select(Settings).where(Settings.key == key)
        )
        setting = result.scalar_one_or_none()
        if setting:
            setting.value = value
            setting.updated_at = datetime.now(timezone.utc)
        else:
            session.add(Settings(key=key, value=value))
        await session.commit()


@router.get("/")
async def get_settings():
    """Get current settings."""
    from jarvis.config.settings import settings as app_settings

    provider = await _get_setting("model_provider") or app_settings.default_provider
    model = await _get_setting("model_name") or app_settings.default_model
    api_key = await _get_setting("api_key")
    ollama_url = await _get_setting("ollama_url") or app_settings.ollama_url

    return SettingsResponse(
        model_provider=provider,
        model_name=model,
        api_key_set=bool(api_key),
        ollama_url=ollama_url,
    )


@router.put("/")
async def update_settings(req: UpdateSettingsRequest):
    """Update settings."""
    updated = {}

    if req.model_provider is not None:
        await _set_setting("model_provider", req.model_provider)
        updated["model_provider"] = req.model_provider

    if req.model_name is not None:
        await _set_setting("model_name", req.model_name)
        updated["model_name"] = req.model_name

    if req.api_key is not None:
        await _set_setting("api_key", req.api_key)
        updated["api_key_set"] = True

    if req.ollama_url is not None:
        await _set_setting("ollama_url", req.ollama_url)
        updated["ollama_url"] = req.ollama_url

    return {"status": "updated", "changes": updated}
