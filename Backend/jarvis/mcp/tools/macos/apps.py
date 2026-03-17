"""Open, close, and switch macOS applications."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.apps")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


class OpenAppTool(Tool):
    name = "open_app"
    description = "Open (launch) a macOS application by name."
    parameters = {
        "type": "object",
        "properties": {
            "app_name": {
                "type": "string",
                "description": "Name of the application to open.",
            },
        },
        "required": ["app_name"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        app_name = args["app_name"]
        try:
            proc = await asyncio.create_subprocess_exec(
                "open", "-a", app_name,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            stdout, stderr = await proc.communicate()
            err = stderr.decode().strip()
            if proc.returncode != 0:
                return ToolResult(output="", success=False, error=err)
            return ToolResult(output=f"Opened {app_name}")
        except Exception as e:
            logger.exception("Open app error")
            return ToolResult(output="", success=False, error=str(e))


class CloseAppTool(Tool):
    name = "close_app"
    description = "Close (quit) a macOS application by name."
    parameters = {
        "type": "object",
        "properties": {
            "app_name": {
                "type": "string",
                "description": "Name of the application to close.",
            },
        },
        "required": ["app_name"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        app_name = args["app_name"]
        try:
            script = f'tell application "{app_name}" to quit'
            stdout, stderr = await _run_applescript(script)
            if stderr and not stdout:
                return ToolResult(output="", success=False, error=stderr)
            return ToolResult(output=f"Closed {app_name}")
        except Exception as e:
            logger.exception("Close app error")
            return ToolResult(output="", success=False, error=str(e))


class SwitchAppTool(Tool):
    name = "switch_app"
    description = "Switch to (activate/bring to front) a macOS application by name."
    parameters = {
        "type": "object",
        "properties": {
            "app_name": {
                "type": "string",
                "description": "Name of the application to switch to.",
            },
        },
        "required": ["app_name"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        app_name = args["app_name"]
        try:
            script = f'''
tell application "{app_name}"
    activate
end tell
return "Switched to {app_name}"'''
            stdout, stderr = await _run_applescript(script)
            if stderr and not stdout:
                return ToolResult(output="", success=False, error=stderr)
            return ToolResult(output=stdout or f"Switched to {app_name}")
        except Exception as e:
            logger.exception("Switch app error")
            return ToolResult(output="", success=False, error=str(e))
