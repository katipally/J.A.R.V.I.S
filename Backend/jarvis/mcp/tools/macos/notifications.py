"""macOS notification tools — send and read notifications."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.notifications")


class NotificationSendTool(Tool):
    name = "notification_send"
    description = "Send a macOS notification via osascript."
    parameters = {
        "type": "object",
        "properties": {
            "title": {
                "type": "string",
                "description": "Notification title.",
            },
            "message": {
                "type": "string",
                "description": "Notification message body.",
            },
            "sound": {
                "type": "string",
                "description": 'Notification sound name (e.g. "Glass", "Ping").',
            },
        },
        "required": ["title", "message"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        title = args["title"].replace('"', '\\"')
        message = args["message"].replace('"', '\\"')
        sound = args.get("sound", "")
        try:
            sound_clause = f' sound name "{sound}"' if sound else ""
            script = (
                f'display notification "{message}" '
                f'with title "{title}"{sound_clause}'
            )
            proc = await asyncio.create_subprocess_exec(
                "osascript", "-e", script,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            stdout, stderr = await proc.communicate()
            err = stderr.decode().strip()
            if proc.returncode != 0:
                return ToolResult(output="", success=False, error=err)
            return ToolResult(output=f"Notification sent: {title}")
        except Exception as e:
            logger.exception("Notification send error")
            return ToolResult(output="", success=False, error=str(e))


class NotificationReadTool(Tool):
    name = "notification_read"
    description = (
        "Read recent macOS notifications (placeholder — "
        "full implementation requires Notification Center API access)."
    )
    parameters = {
        "type": "object",
        "properties": {
            "count": {
                "type": "integer",
                "description": "Number of recent notifications to retrieve.",
                "default": 10,
            },
        },
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        # Placeholder: macOS does not expose a public CLI to read Notification Center
        return ToolResult(
            output=(
                "Reading Notification Center is not yet supported. "
                "macOS does not provide a public CLI or AppleScript API "
                "for reading past notifications. A future implementation "
                "may use the private notification database or accessibility APIs."
            ),
            success=True,
            metadata={"placeholder": True},
        )
