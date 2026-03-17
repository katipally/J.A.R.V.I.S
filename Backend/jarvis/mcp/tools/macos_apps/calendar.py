"""Calendar.app management tool via AppleScript."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS_APPS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos_apps.calendar")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


class CalendarManageTool(Tool):
    name = "calendar_manage"
    description = (
        "Manage Calendar.app events: list, create, or delete events via AppleScript."
    )
    parameters = {
        "type": "object",
        "properties": {
            "action": {
                "type": "string",
                "enum": ["list", "create", "delete"],
                "description": "Action to perform on calendar events.",
            },
            "title": {
                "type": "string",
                "description": "Event title (required for create/delete).",
            },
            "date": {
                "type": "string",
                "description": "Event date in YYYY-MM-DD format.",
            },
            "time": {
                "type": "string",
                "description": "Event start time in HH:MM format (24h).",
            },
            "duration": {
                "type": "integer",
                "description": "Event duration in minutes (default 60).",
            },
            "calendar_name": {
                "type": "string",
                "description": "Calendar name (default: first calendar).",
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
                return await self._list_events(args)
            elif action == "create":
                return await self._create_event(args)
            elif action == "delete":
                return await self._delete_event(args)
            else:
                return ToolResult(output=f"Unknown action: {action}", success=False)
        except Exception as e:
            logger.exception("Calendar tool error")
            return ToolResult(output="", success=False, error=str(e))

    async def _list_events(self, args: dict[str, Any]) -> ToolResult:
        date_filter = args.get("date", "")
        cal = args.get("calendar_name", "")
        cal_clause = f'of calendar "{cal}"' if cal else "of first calendar"
        if date_filter:
            script = f'''
tell application "Calendar"
    set startDate to date "{date_filter}"
    set endDate to startDate + 1 * days
    set evts to (every event {cal_clause} whose start date >= startDate and start date < endDate)
    set output to ""
    repeat with e in evts
        set output to output & summary of e & " | " & start date of e & linefeed
    end repeat
    return output
end tell'''
        else:
            script = f'''
tell application "Calendar"
    set evts to (every event {cal_clause})
    set output to ""
    set counter to 0
    repeat with e in evts
        if counter >= 20 then exit repeat
        set output to output & summary of e & " | " & start date of e & linefeed
        set counter to counter + 1
    end repeat
    return output
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "No events found.")

    async def _create_event(self, args: dict[str, Any]) -> ToolResult:
        title = args.get("title")
        date = args.get("date")
        time_ = args.get("time", "09:00")
        duration = args.get("duration", 60)
        cal = args.get("calendar_name", "")
        if not title or not date:
            return ToolResult(
                output="", success=False,
                error="'title' and 'date' are required for creating an event.",
            )
        cal_clause = f'calendar "{cal}"' if cal else "first calendar"
        script = f'''
tell application "Calendar"
    set startDate to date "{date} {time_}"
    set endDate to startDate + {duration} * minutes
    tell {cal_clause}
        make new event with properties {{summary:"{title}", start date:startDate, end date:endDate}}
    end tell
    return "Event created: {title} on {date} at {time_}"
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout)

    async def _delete_event(self, args: dict[str, Any]) -> ToolResult:
        title = args.get("title")
        cal = args.get("calendar_name", "")
        if not title:
            return ToolResult(
                output="", success=False,
                error="'title' is required for deleting an event.",
            )
        cal_clause = f'calendar "{cal}"' if cal else "first calendar"
        script = f'''
tell application "Calendar"
    tell {cal_clause}
        set evts to (every event whose summary is "{title}")
        repeat with e in evts
            delete e
        end repeat
    end tell
    return "Deleted events matching: {title}"
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout)
