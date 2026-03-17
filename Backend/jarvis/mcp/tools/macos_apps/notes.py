"""Notes.app management tool via AppleScript."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS_APPS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos_apps.notes")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


class NotesManageTool(Tool):
    name = "notes_manage"
    description = "Manage Notes.app: list, create, or search notes via AppleScript."
    parameters = {
        "type": "object",
        "properties": {
            "action": {
                "type": "string",
                "enum": ["list", "create", "search"],
                "description": "Action to perform.",
            },
            "title": {
                "type": "string",
                "description": "Note title (required for create).",
            },
            "content": {
                "type": "string",
                "description": "Note body content (for create).",
            },
            "folder": {
                "type": "string",
                "description": "Notes folder name (default: Notes).",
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
            elif action == "search":
                return await self._search(args)
            else:
                return ToolResult(output=f"Unknown action: {action}", success=False)
        except Exception as e:
            logger.exception("Notes tool error")
            return ToolResult(output="", success=False, error=str(e))

    async def _list(self, args: dict[str, Any]) -> ToolResult:
        folder = args.get("folder", "")
        folder_clause = f'folder "{folder}"' if folder else "default account"
        script = f'''
tell application "Notes"
    set nts to every note of {folder_clause}
    set output to ""
    set counter to 0
    repeat with n in nts
        if counter >= 30 then exit repeat
        set output to output & name of n & " | " & modification date of n & linefeed
        set counter to counter + 1
    end repeat
    return output
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "No notes found.")

    async def _create(self, args: dict[str, Any]) -> ToolResult:
        title = args.get("title")
        content = args.get("content", "")
        folder = args.get("folder", "")
        if not title:
            return ToolResult(output="", success=False, error="'title' is required.")
        body = f"<h1>{title}</h1><br>{content}" if content else f"<h1>{title}</h1>"
        folder_clause = f'folder "{folder}"' if folder else "default account"
        script = f'''
tell application "Notes"
    tell {folder_clause}
        make new note with properties {{body:"{body}"}}
    end tell
    return "Created note: {title}"
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout)

    async def _search(self, args: dict[str, Any]) -> ToolResult:
        title = args.get("title", "")
        content = args.get("content", "")
        query = title or content
        if not query:
            return ToolResult(output="", success=False, error="Provide 'title' or 'content' to search.")
        script = f'''
tell application "Notes"
    set nts to (every note whose name contains "{query}")
    set output to ""
    set counter to 0
    repeat with n in nts
        if counter >= 20 then exit repeat
        set output to output & name of n & " | " & modification date of n & linefeed
        set counter to counter + 1
    end repeat
    return output
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "No matching notes found.")
