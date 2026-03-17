"""Mail.app tools via AppleScript."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS_APPS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos_apps.mail")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


class MailComposeTool(Tool):
    name = "mail_compose"
    description = "Compose and send an email via Mail.app AppleScript."
    parameters = {
        "type": "object",
        "properties": {
            "to": {
                "type": "string",
                "description": "Recipient email address.",
            },
            "subject": {
                "type": "string",
                "description": "Email subject line.",
            },
            "body": {
                "type": "string",
                "description": "Email body content.",
            },
        },
        "required": ["to", "subject", "body"],
    }
    category = CATEGORY_MACOS_APPS
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        to = args["to"]
        subject = args["subject"]
        body = args["body"]
        try:
            script = f'''
tell application "Mail"
    set newMsg to make new outgoing message with properties {{subject:"{subject}", content:"{body}", visible:true}}
    tell newMsg
        make new to recipient at end of to recipients with properties {{address:"{to}"}}
    end tell
    send newMsg
    return "Email sent to {to} with subject: {subject}"
end tell'''
            stdout, stderr = await _run_applescript(script)
            if stderr and not stdout:
                return ToolResult(output="", success=False, error=stderr)
            return ToolResult(output=stdout)
        except Exception as e:
            logger.exception("Mail compose error")
            return ToolResult(output="", success=False, error=str(e))


class MailReadTool(Tool):
    name = "mail_read"
    description = "Read recent emails from Mail.app inbox."
    parameters = {
        "type": "object",
        "properties": {
            "count": {
                "type": "integer",
                "description": "Number of emails to read (default 10).",
            },
            "mailbox": {
                "type": "string",
                "description": "Mailbox name (default: INBOX).",
            },
        },
    }
    category = CATEGORY_MACOS_APPS
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        count = args.get("count", 10)
        mailbox = args.get("mailbox", "INBOX")
        try:
            script = f'''
tell application "Mail"
    set msgs to messages of mailbox "{mailbox}" of first account
    set output to ""
    set counter to 0
    repeat with m in msgs
        if counter >= {count} then exit repeat
        set output to output & "From: " & sender of m & linefeed
        set output to output & "Subject: " & subject of m & linefeed
        set output to output & "Date: " & date received of m & linefeed
        set output to output & "---" & linefeed
        set counter to counter + 1
    end repeat
    return output
end tell'''
            stdout, stderr = await _run_applescript(script)
            if stderr and not stdout:
                return ToolResult(output="", success=False, error=stderr)
            return ToolResult(output=stdout or "No emails found.")
        except Exception as e:
            logger.exception("Mail read error")
            return ToolResult(output="", success=False, error=str(e))
