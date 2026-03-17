"""Window management via AppleScript / System Events."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.window")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


class WindowManageTool(Tool):
    name = "window_manage"
    description = (
        "Manage application windows: move, resize, minimize, maximize, "
        "fullscreen, or tile left/right."
    )
    parameters = {
        "type": "object",
        "properties": {
            "action": {
                "type": "string",
                "enum": [
                    "move", "resize", "minimize", "maximize",
                    "fullscreen", "tile_left", "tile_right",
                ],
                "description": "Window management action to perform.",
            },
            "app_name": {
                "type": "string",
                "description": "Application name (defaults to frontmost app).",
            },
            "x": {
                "type": "integer",
                "description": "X position for move action.",
            },
            "y": {
                "type": "integer",
                "description": "Y position for move action.",
            },
            "width": {
                "type": "integer",
                "description": "Width for resize action.",
            },
            "height": {
                "type": "integer",
                "description": "Height for resize action.",
            },
        },
        "required": ["action"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        action = args["action"]
        app_name = args.get("app_name", "")
        try:
            handler = {
                "move": self._move,
                "resize": self._resize,
                "minimize": self._minimize,
                "maximize": self._maximize,
                "fullscreen": self._fullscreen,
                "tile_left": self._tile_left,
                "tile_right": self._tile_right,
            }.get(action)
            if not handler:
                return ToolResult(output=f"Unknown action: {action}", success=False)
            return await handler(args, app_name)
        except Exception as e:
            logger.exception("Window manage error")
            return ToolResult(output="", success=False, error=str(e))

    def _app_tell(self, app_name: str) -> str:
        if app_name:
            return f'tell application "{app_name}"'
        return (
            'tell application (path to frontmost application as text)'
        )

    async def _move(self, args: dict[str, Any], app_name: str) -> ToolResult:
        x = args.get("x", 0)
        y = args.get("y", 0)
        script = f'''
{self._app_tell(app_name)}
    set position of front window to {{{x}, {y}}}
end tell
return "Moved window to ({x}, {y})"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or f"Moved window to ({x}, {y})")

    async def _resize(self, args: dict[str, Any], app_name: str) -> ToolResult:
        w = args.get("width", 800)
        h = args.get("height", 600)
        script = f'''
{self._app_tell(app_name)}
    set size of front window to {{{w}, {h}}}
end tell
return "Resized window to {w}x{h}"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or f"Resized window to {w}x{h}")

    async def _minimize(self, _args: dict[str, Any], app_name: str) -> ToolResult:
        script = f'''
{self._app_tell(app_name)}
    set miniaturized of front window to true
end tell
return "Minimized window"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "Minimized window")

    async def _maximize(self, _args: dict[str, Any], app_name: str) -> ToolResult:
        # Get screen size and set window to fill it
        script = f'''
tell application "Finder"
    set screenBounds to bounds of window of desktop
end tell
set screenW to item 3 of screenBounds
set screenH to item 4 of screenBounds
{self._app_tell(app_name)}
    set bounds of front window to {{0, 25, screenW, screenH}}
end tell
return "Maximized window"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "Maximized window")

    async def _fullscreen(self, _args: dict[str, Any], app_name: str) -> ToolResult:
        app_clause = f'process "{app_name}"' if app_name else "first application process whose frontmost is true"
        script = f'''
tell application "System Events"
    tell {app_clause}
        set value of attribute "AXFullScreen" of window 1 to true
    end tell
end tell
return "Toggled fullscreen"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "Toggled fullscreen")

    async def _tile_left(self, _args: dict[str, Any], app_name: str) -> ToolResult:
        script = f'''
tell application "Finder"
    set screenBounds to bounds of window of desktop
end tell
set screenW to item 3 of screenBounds
set screenH to item 4 of screenBounds
set halfW to screenW / 2
{self._app_tell(app_name)}
    set bounds of front window to {{0, 25, halfW, screenH}}
end tell
return "Tiled window left"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "Tiled window left")

    async def _tile_right(self, _args: dict[str, Any], app_name: str) -> ToolResult:
        script = f'''
tell application "Finder"
    set screenBounds to bounds of window of desktop
end tell
set screenW to item 3 of screenBounds
set screenH to item 4 of screenBounds
set halfW to screenW / 2
{self._app_tell(app_name)}
    set bounds of front window to {{halfW, 25, screenW, screenH}}
end tell
return "Tiled window right"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "Tiled window right")
