"""Run macOS Shortcuts via the shortcuts CLI."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.shortcuts")


class RunShortcutTool(Tool):
    name = "run_shortcut"
    description = "Run a macOS Shortcut by name via the shortcuts CLI."
    parameters = {
        "type": "object",
        "properties": {
            "name": {
                "type": "string",
                "description": "Name of the Shortcut to run.",
            },
            "input": {
                "type": "string",
                "description": "Optional input text to pass to the Shortcut.",
            },
        },
        "required": ["name"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        name = args["name"]
        input_text = args.get("input")
        try:
            cmd = ["shortcuts", "run", name]
            stdin_data = None
            if input_text:
                cmd.extend(["-i", "-"])
                stdin_data = input_text.encode()

            proc = await asyncio.create_subprocess_exec(
                *cmd,
                stdin=asyncio.subprocess.PIPE if stdin_data else None,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            stdout, stderr = await proc.communicate(input=stdin_data)
            out = stdout.decode().strip()
            err = stderr.decode().strip()
            if proc.returncode != 0:
                return ToolResult(output=err or out, success=False, error=err)
            return ToolResult(output=out or f"Shortcut '{name}' executed.")
        except Exception as e:
            logger.exception("Run shortcut error")
            return ToolResult(output="", success=False, error=str(e))
