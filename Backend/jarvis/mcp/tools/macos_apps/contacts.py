"""Contacts.app management tool via AppleScript."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS_APPS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos_apps.contacts")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


class ContactsManageTool(Tool):
    name = "contacts_manage"
    description = "Search and read contacts from Contacts.app via AppleScript."
    parameters = {
        "type": "object",
        "properties": {
            "action": {
                "type": "string",
                "enum": ["search", "get"],
                "description": "Action: 'search' by name/query, or 'get' a specific contact.",
            },
            "query": {
                "type": "string",
                "description": "Search query (name, email, or phone).",
            },
        },
        "required": ["action", "query"],
    }
    category = CATEGORY_MACOS_APPS
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        action = args["action"]
        query = args.get("query", "")
        try:
            if action == "search":
                return await self._search(query)
            elif action == "get":
                return await self._get(query)
            else:
                return ToolResult(output=f"Unknown action: {action}", success=False)
        except Exception as e:
            logger.exception("Contacts tool error")
            return ToolResult(output="", success=False, error=str(e))

    async def _search(self, query: str) -> ToolResult:
        script = f'''
tell application "Contacts"
    set results to (every person whose name contains "{query}")
    set output to ""
    set counter to 0
    repeat with p in results
        if counter >= 20 then exit repeat
        set output to output & name of p
        if (count of emails of p) > 0 then
            set output to output & " | " & value of first email of p
        end if
        if (count of phones of p) > 0 then
            set output to output & " | " & value of first phone of p
        end if
        set output to output & linefeed
        set counter to counter + 1
    end repeat
    return output
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "No contacts found.")

    async def _get(self, query: str) -> ToolResult:
        script = f'''
tell application "Contacts"
    set results to (every person whose name is "{query}")
    if (count of results) = 0 then return "Contact not found: {query}"
    set p to first item of results
    set output to "Name: " & name of p & linefeed
    repeat with e in emails of p
        set output to output & "Email: " & value of e & linefeed
    end repeat
    repeat with ph in phones of p
        set output to output & "Phone: " & value of ph & linefeed
    end repeat
    if organization of p is not missing value then
        set output to output & "Organization: " & organization of p & linefeed
    end if
    if job title of p is not missing value then
        set output to output & "Job Title: " & job title of p & linefeed
    end if
    return output
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout)
