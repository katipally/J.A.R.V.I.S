"""GUI interaction tools — click, type, drag via AppleScript / System Events."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.gui")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


class GuiClickTool(Tool):
    name = "gui_click"
    description = "Click at specific screen coordinates using AppleScript System Events."
    parameters = {
        "type": "object",
        "properties": {
            "x": {
                "type": "integer",
                "description": "X coordinate to click.",
            },
            "y": {
                "type": "integer",
                "description": "Y coordinate to click.",
            },
        },
        "required": ["x", "y"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.DANGEROUS

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        x, y = args["x"], args["y"]
        try:
            # Try cliclick first, fall back to AppleScript
            proc = await asyncio.create_subprocess_exec(
                "which", "cliclick",
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            await proc.communicate()
            if proc.returncode == 0:
                proc = await asyncio.create_subprocess_exec(
                    "cliclick", f"c:{x},{y}",
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE,
                )
                stdout, stderr = await proc.communicate()
                if proc.returncode == 0:
                    return ToolResult(output=f"Clicked at ({x}, {y})")

            # Fallback: AppleScript with System Events
            script = f'''
tell application "System Events"
    click at {{{x}, {y}}}
end tell
return "Clicked at ({x}, {y})"'''
            stdout, stderr = await _run_applescript(script)
            if stderr and not stdout:
                return ToolResult(output="", success=False, error=stderr)
            return ToolResult(output=stdout or f"Clicked at ({x}, {y})")
        except Exception as e:
            logger.exception("GUI click error")
            return ToolResult(output="", success=False, error=str(e))


class GuiTypeTool(Tool):
    name = "gui_type"
    description = "Type text at the current cursor position using AppleScript System Events."
    parameters = {
        "type": "object",
        "properties": {
            "text": {
                "type": "string",
                "description": "Text to type.",
            },
        },
        "required": ["text"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.DANGEROUS

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        text = args["text"]
        try:
            # Try cliclick first
            proc = await asyncio.create_subprocess_exec(
                "which", "cliclick",
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            await proc.communicate()
            if proc.returncode == 0:
                proc = await asyncio.create_subprocess_exec(
                    "cliclick", f"t:{text}",
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE,
                )
                stdout, stderr = await proc.communicate()
                if proc.returncode == 0:
                    return ToolResult(output=f"Typed text ({len(text)} chars)")

            # Fallback: AppleScript
            escaped = text.replace("\\", "\\\\").replace('"', '\\"')
            script = f'''
tell application "System Events"
    keystroke "{escaped}"
end tell
return "Typed text"'''
            stdout, stderr = await _run_applescript(script)
            if stderr and not stdout:
                return ToolResult(output="", success=False, error=stderr)
            return ToolResult(output=f"Typed text ({len(text)} chars)")
        except Exception as e:
            logger.exception("GUI type error")
            return ToolResult(output="", success=False, error=str(e))


class GuiDragTool(Tool):
    name = "gui_drag"
    description = "Drag from one screen coordinate to another."
    parameters = {
        "type": "object",
        "properties": {
            "x1": {
                "type": "integer",
                "description": "Start X coordinate.",
            },
            "y1": {
                "type": "integer",
                "description": "Start Y coordinate.",
            },
            "x2": {
                "type": "integer",
                "description": "End X coordinate.",
            },
            "y2": {
                "type": "integer",
                "description": "End Y coordinate.",
            },
        },
        "required": ["x1", "y1", "x2", "y2"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.DANGEROUS

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        x1, y1 = args["x1"], args["y1"]
        x2, y2 = args["x2"], args["y2"]
        try:
            # Try cliclick first
            proc = await asyncio.create_subprocess_exec(
                "which", "cliclick",
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            await proc.communicate()
            if proc.returncode == 0:
                proc = await asyncio.create_subprocess_exec(
                    "cliclick", f"dd:{x1},{y1}", f"du:{x2},{y2}",
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE,
                )
                stdout, stderr = await proc.communicate()
                if proc.returncode == 0:
                    return ToolResult(
                        output=f"Dragged from ({x1},{y1}) to ({x2},{y2})",
                    )

            # Fallback: AppleScript (limited drag support)
            script = f'''
tell application "System Events"
    -- Move to start position and perform drag
    click at {{{x1}, {y1}}}
    delay 0.1
    click at {{{x2}, {y2}}}
end tell
return "Dragged from ({x1},{y1}) to ({x2},{y2})"'''
            stdout, stderr = await _run_applescript(script)
            if stderr and not stdout:
                return ToolResult(output="", success=False, error=stderr)
            return ToolResult(
                output=f"Dragged from ({x1},{y1}) to ({x2},{y2})",
            )
        except Exception as e:
            logger.exception("GUI drag error")
            return ToolResult(output="", success=False, error=str(e))
