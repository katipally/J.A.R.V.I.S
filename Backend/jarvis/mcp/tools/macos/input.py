"""Simulate keyboard shortcuts and mouse actions via AppleScript System Events."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.input")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


# Map of common modifier names to AppleScript key codes
_MODIFIER_MAP = {
    "command": "command down",
    "cmd": "command down",
    "shift": "shift down",
    "option": "option down",
    "alt": "option down",
    "control": "control down",
    "ctrl": "control down",
}


class InputSimulateTool(Tool):
    name = "input_simulate"
    description = (
        "Simulate keyboard shortcuts or mouse actions using "
        "AppleScript System Events."
    )
    parameters = {
        "type": "object",
        "properties": {
            "type": {
                "type": "string",
                "enum": ["keyboard", "mouse"],
                "description": "Type of input simulation.",
            },
            "keys": {
                "type": "string",
                "description": (
                    "Keys to press for keyboard type. "
                    'Format: "command+c", "shift+command+s", "return", etc.'
                ),
            },
            "x": {
                "type": "integer",
                "description": "X coordinate for mouse action.",
            },
            "y": {
                "type": "integer",
                "description": "Y coordinate for mouse action.",
            },
            "action": {
                "type": "string",
                "enum": ["click", "double_click", "right_click"],
                "description": "Mouse action type (default: click).",
                "default": "click",
            },
        },
        "required": ["type"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.DANGEROUS

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        input_type = args["type"]
        try:
            if input_type == "keyboard":
                return await self._keyboard(args)
            elif input_type == "mouse":
                return await self._mouse(args)
            else:
                return ToolResult(
                    output=f"Unknown input type: {input_type}", success=False,
                )
        except Exception as e:
            logger.exception("Input simulation error")
            return ToolResult(output="", success=False, error=str(e))

    async def _keyboard(self, args: dict[str, Any]) -> ToolResult:
        keys = args.get("keys", "")
        if not keys:
            return ToolResult(output="", success=False, error="'keys' is required for keyboard input.")

        parts = [k.strip().lower() for k in keys.split("+")]
        modifiers = []
        key_char = ""
        for part in parts:
            if part in _MODIFIER_MAP:
                modifiers.append(_MODIFIER_MAP[part])
            else:
                key_char = part

        if modifiers and key_char:
            mod_str = ", ".join(modifiers)
            script = f'''
tell application "System Events"
    keystroke "{key_char}" using {{{mod_str}}}
end tell
return "Pressed {keys}"'''
        elif key_char in ("return", "enter", "tab", "escape", "delete", "space"):
            key_code_map = {
                "return": 36, "enter": 76, "tab": 48,
                "escape": 53, "delete": 51, "space": 49,
            }
            code = key_code_map.get(key_char, 36)
            mod_str = ", ".join(modifiers) if modifiers else ""
            using = f" using {{{mod_str}}}" if mod_str else ""
            script = f'''
tell application "System Events"
    key code {code}{using}
end tell
return "Pressed {keys}"'''
        else:
            script = f'''
tell application "System Events"
    keystroke "{key_char}"
end tell
return "Pressed {keys}"'''

        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or f"Pressed {keys}")

    async def _mouse(self, args: dict[str, Any]) -> ToolResult:
        x = args.get("x")
        y = args.get("y")
        action = args.get("action", "click")
        if x is None or y is None:
            return ToolResult(
                output="", success=False,
                error="'x' and 'y' are required for mouse input.",
            )

        if action == "click":
            script = f'''
tell application "System Events"
    click at {{{x}, {y}}}
end tell
return "Clicked at ({x}, {y})"'''
        elif action == "double_click":
            script = f'''
tell application "System Events"
    click at {{{x}, {y}}}
    delay 0.05
    click at {{{x}, {y}}}
end tell
return "Double-clicked at ({x}, {y})"'''
        elif action == "right_click":
            # Use cliclick for right-click if available, otherwise use Control+click
            script = f'''
tell application "System Events"
    -- Control+click simulates right-click
    click at {{{x}, {y}}} with {{control down}}
end tell
return "Right-clicked at ({x}, {y})"'''
        else:
            return ToolResult(output=f"Unknown mouse action: {action}", success=False)

        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or f"{action} at ({x}, {y})")
