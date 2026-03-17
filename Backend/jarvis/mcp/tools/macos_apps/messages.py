"""Messages.app tool via AppleScript."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS_APPS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos_apps.messages")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


class MessagesSendTool(Tool):
    name = "messages_send"
    description = "Send an iMessage via Messages.app AppleScript."
    parameters = {
        "type": "object",
        "properties": {
            "to": {
                "type": "string",
                "description": "Recipient phone number or email address.",
            },
            "content": {
                "type": "string",
                "description": "Message text to send.",
            },
        },
        "required": ["to", "content"],
    }
    category = CATEGORY_MACOS_APPS
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        to = args["to"]
        content = args["content"]
        try:
            script = f'''
tell application "Messages"
    set targetService to 1st account whose service type = iMessage
    set targetBuddy to participant "{to}" of targetService
    send "{content}" to targetBuddy
    return "Message sent to {to}"
end tell'''
            stdout, stderr = await _run_applescript(script)
            if stderr and not stdout:
                return ToolResult(output="", success=False, error=stderr)
            return ToolResult(output=stdout)
        except Exception as e:
            logger.exception("Messages send error")
            return ToolResult(output="", success=False, error=str(e))
