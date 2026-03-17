"""Clipboard read/write via pbpaste and pbcopy."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.clipboard")


class ClipboardReadTool(Tool):
    name = "clipboard_read"
    description = "Read the current macOS clipboard contents (pbpaste)."
    parameters = {
        "type": "object",
        "properties": {},
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        try:
            proc = await asyncio.create_subprocess_exec(
                "pbpaste",
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            stdout, stderr = await proc.communicate()
            out = stdout.decode()
            if proc.returncode != 0:
                return ToolResult(
                    output="", success=False,
                    error=stderr.decode().strip(),
                )
            return ToolResult(output=out)
        except Exception as e:
            logger.exception("Clipboard read error")
            return ToolResult(output="", success=False, error=str(e))


class ClipboardWriteTool(Tool):
    name = "clipboard_write"
    description = "Write content to the macOS clipboard (pbcopy)."
    parameters = {
        "type": "object",
        "properties": {
            "content": {
                "type": "string",
                "description": "Content to copy to clipboard.",
            },
        },
        "required": ["content"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        content = args["content"]
        try:
            proc = await asyncio.create_subprocess_exec(
                "pbcopy",
                stdin=asyncio.subprocess.PIPE,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            _, stderr = await proc.communicate(input=content.encode())
            if proc.returncode != 0:
                return ToolResult(
                    output="", success=False,
                    error=stderr.decode().strip(),
                )
            return ToolResult(output=f"Copied {len(content)} characters to clipboard.")
        except Exception as e:
            logger.exception("Clipboard write error")
            return ToolResult(output="", success=False, error=str(e))
