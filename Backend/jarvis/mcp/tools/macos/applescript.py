"""Run AppleScript via osascript subprocess."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.applescript")


class RunAppleScriptTool(Tool):
    name = "run_applescript"
    description = "Execute an AppleScript snippet via osascript and return the output."
    parameters = {
        "type": "object",
        "properties": {
            "script": {
                "type": "string",
                "description": "The AppleScript code to execute.",
            },
        },
        "required": ["script"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.DANGEROUS

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        script = args["script"]
        try:
            proc = await asyncio.create_subprocess_exec(
                "osascript", "-e", script,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            stdout, stderr = await proc.communicate()
            out = stdout.decode().strip()
            err = stderr.decode().strip()
            if proc.returncode != 0:
                return ToolResult(output=err or out, success=False, error=err)
            return ToolResult(output=out)
        except Exception as e:
            logger.exception("AppleScript execution error")
            return ToolResult(output="", success=False, error=str(e))
