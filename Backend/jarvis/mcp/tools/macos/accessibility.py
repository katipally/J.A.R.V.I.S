"""Perform accessibility actions via AppleScript / System Events."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.accessibility")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


class AccessibilityActionTool(Tool):
    name = "accessibility_action"
    description = (
        "Perform a macOS accessibility action via System Events AppleScript "
        "(e.g. click button, select menu item, read UI element)."
    )
    parameters = {
        "type": "object",
        "properties": {
            "action": {
                "type": "string",
                "description": (
                    "Accessibility action to perform: click, press, select, "
                    "read, list_elements."
                ),
            },
            "target": {
                "type": "string",
                "description": (
                    "Target UI element description "
                    '(e.g. \'button "OK"\', \'menu item "Copy"\').'
                ),
            },
            "app": {
                "type": "string",
                "description": "Application name to target (optional).",
            },
        },
        "required": ["action"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        action = args["action"]
        target = args.get("target", "")
        app = args.get("app", "")
        try:
            if action == "click":
                return await self._click(target, app)
            elif action == "press":
                return await self._press(target, app)
            elif action == "select":
                return await self._select(target, app)
            elif action == "read":
                return await self._read(target, app)
            elif action == "list_elements":
                return await self._list_elements(app)
            else:
                return ToolResult(
                    output=f"Unknown action: {action}", success=False,
                )
        except Exception as e:
            logger.exception("Accessibility action error")
            return ToolResult(output="", success=False, error=str(e))

    async def _click(self, target: str, app: str) -> ToolResult:
        app_clause = f'process "{app}"' if app else "first application process whose frontmost is true"
        script = f'''
tell application "System Events"
    tell {app_clause}
        click {target}
    end tell
end tell
return "Clicked {target}"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or f"Clicked {target}")

    async def _press(self, target: str, app: str) -> ToolResult:
        app_clause = f'process "{app}"' if app else "first application process whose frontmost is true"
        script = f'''
tell application "System Events"
    tell {app_clause}
        keystroke {target}
    end tell
end tell
return "Pressed {target}"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or f"Pressed {target}")

    async def _select(self, target: str, app: str) -> ToolResult:
        app_clause = f'process "{app}"' if app else "first application process whose frontmost is true"
        script = f'''
tell application "System Events"
    tell {app_clause}
        select {target}
    end tell
end tell
return "Selected {target}"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or f"Selected {target}")

    async def _read(self, target: str, app: str) -> ToolResult:
        app_clause = f'process "{app}"' if app else "first application process whose frontmost is true"
        if target:
            script = f'''
tell application "System Events"
    tell {app_clause}
        return value of {target}
    end tell
end tell'''
        else:
            script = f'''
tell application "System Events"
    tell {app_clause}
        return description of every UI element of window 1
    end tell
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout)

    async def _list_elements(self, app: str) -> ToolResult:
        app_clause = f'process "{app}"' if app else "first application process whose frontmost is true"
        script = f'''
tell application "System Events"
    tell {app_clause}
        set elems to every UI element of window 1
        set output to ""
        repeat with e in elems
            set output to output & (class of e as string) & ": " & (description of e) & linefeed
        end repeat
        return output
    end tell
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "No elements found.")
