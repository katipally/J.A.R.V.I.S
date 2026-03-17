"""Reminders.app management tool via AppleScript."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS_APPS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos_apps.reminders")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


class RemindersManageTool(Tool):
    name = "reminders_manage"
    description = (
        "Manage Reminders.app: list, create, complete, or delete reminders via AppleScript."
    )
    parameters = {
        "type": "object",
        "properties": {
            "action": {
                "type": "string",
                "enum": ["list", "create", "complete", "delete"],
                "description": "Action to perform.",
            },
            "title": {
                "type": "string",
                "description": "Reminder title (required for create/complete/delete).",
            },
            "due_date": {
                "type": "string",
                "description": "Due date in YYYY-MM-DD format.",
            },
            "list_name": {
                "type": "string",
                "description": "Reminders list name (default: default list).",
            },
        },
        "required": ["action"],
    }
    category = CATEGORY_MACOS_APPS
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        action = args["action"]
        try:
            if action == "list":
                return await self._list(args)
            elif action == "create":
                return await self._create(args)
            elif action == "complete":
                return await self._complete(args)
            elif action == "delete":
                return await self._delete(args)
            else:
                return ToolResult(output=f"Unknown action: {action}", success=False)
        except Exception as e:
            logger.exception("Reminders tool error")
            return ToolResult(output="", success=False, error=str(e))

    async def _list(self, args: dict[str, Any]) -> ToolResult:
        list_name = args.get("list_name", "")
        list_clause = f'list "{list_name}"' if list_name else "default list"
        script = f'''
tell application "Reminders"
    set rems to (every reminder of {list_clause} whose completed is false)
    set output to ""
    repeat with r in rems
        set output to output & name of r
        if due date of r is not missing value then
            set output to output & " | due: " & due date of r
        end if
        set output to output & linefeed
    end repeat
    return output
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "No incomplete reminders found.")

    async def _create(self, args: dict[str, Any]) -> ToolResult:
        title = args.get("title")
        if not title:
            return ToolResult(output="", success=False, error="'title' is required.")
        list_name = args.get("list_name", "")
        due = args.get("due_date", "")
        list_clause = f'list "{list_name}"' if list_name else "default list"
        due_prop = f', due date:date "{due}"' if due else ""
        script = f'''
tell application "Reminders"
    tell {list_clause}
        make new reminder with properties {{name:"{title}"{due_prop}}}
    end tell
    return "Created reminder: {title}"
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout)

    async def _complete(self, args: dict[str, Any]) -> ToolResult:
        title = args.get("title")
        if not title:
            return ToolResult(output="", success=False, error="'title' is required.")
        list_name = args.get("list_name", "")
        list_clause = f'list "{list_name}"' if list_name else "default list"
        script = f'''
tell application "Reminders"
    set rems to (every reminder of {list_clause} whose name is "{title}")
    repeat with r in rems
        set completed of r to true
    end repeat
    return "Completed reminder: {title}"
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout)

    async def _delete(self, args: dict[str, Any]) -> ToolResult:
        title = args.get("title")
        if not title:
            return ToolResult(output="", success=False, error="'title' is required.")
        list_name = args.get("list_name", "")
        list_clause = f'list "{list_name}"' if list_name else "default list"
        script = f'''
tell application "Reminders"
    set rems to (every reminder of {list_clause} whose name is "{title}")
    repeat with r in rems
        delete r
    end repeat
    return "Deleted reminder: {title}"
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout)
