"""Active app info tool via AppleScript."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_SCREEN
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.screen.active_app")


class ActiveAppInfoTool(Tool):
    name = "active_app_info"
    description = (
        "Get the current foreground application name, window title, "
        "and list all running applications."
    )
    parameters = {
        "type": "object",
        "properties": {},
    }
    category = CATEGORY_SCREEN
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        try:
            # Get frontmost app and window title
            script_front = '''
tell application "System Events"
    set frontApp to name of first application process whose frontmost is true
    set windowTitle to ""
    try
        set windowTitle to name of front window of (first application process whose frontmost is true)
    end try
    return frontApp & "|" & windowTitle
end tell'''
            # Get all running apps
            script_apps = '''
tell application "System Events"
    set appNames to name of every application process whose background only is false
    set output to ""
    repeat with a in appNames
        set output to output & a & linefeed
    end repeat
    return output
end tell'''
            proc_front = await asyncio.create_subprocess_exec(
                "osascript", "-e", script_front,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            proc_apps = await asyncio.create_subprocess_exec(
                "osascript", "-e", script_apps,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            front_out, front_err = await proc_front.communicate()
            apps_out, apps_err = await proc_apps.communicate()

            front_text = front_out.decode().strip()
            parts = front_text.split("|", 1)
            front_app = parts[0] if parts else "Unknown"
            window_title = parts[1] if len(parts) > 1 else ""

            running_apps = apps_out.decode().strip()
            output_lines = [
                f"Foreground App: {front_app}",
                f"Window Title: {window_title}" if window_title else "",
                "",
                "Running Applications:",
                running_apps,
            ]
            output = "\n".join(line for line in output_lines if line or line == "")

            return ToolResult(
                output=output,
                metadata={"foreground_app": front_app, "window_title": window_title},
            )
        except Exception as e:
            logger.exception("Active app info error")
            return ToolResult(output="", success=False, error=str(e))
