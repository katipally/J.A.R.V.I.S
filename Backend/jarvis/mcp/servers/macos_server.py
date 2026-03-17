"""macOS MCP Server — Wraps macOS control, apps, and screen tools."""

import asyncio
import subprocess
import os
import sys
from pathlib import Path
from mcp.server import Server
from mcp.server.stdio import stdio_server
import mcp.types as types

server = Server("jarvis-macos")


@server.list_tools()
async def list_tools() -> list[types.Tool]:
    """macOS-specific tools. Shell execution and file search are handled by DeepAgents built-ins."""
    return [
        types.Tool(
            name="run_applescript",
            description="Execute AppleScript code for macOS app automation, GUI control, and system scripting.",
            inputSchema={
                "type": "object",
                "properties": {
                    "script": {"type": "string", "description": "AppleScript code to execute"},
                },
                "required": ["script"],
            },
        ),
        types.Tool(
            name="run_jxa",
            description="Execute JavaScript for Automation (JXA) code for macOS scripting.",
            inputSchema={
                "type": "object",
                "properties": {
                    "script": {"type": "string", "description": "JXA code to execute"},
                },
                "required": ["script"],
            },
        ),
        types.Tool(
            name="open_app",
            description="Open a macOS application by name.",
            inputSchema={
                "type": "object",
                "properties": {
                    "app_name": {"type": "string", "description": "Application name (e.g., 'Safari', 'Terminal')"},
                },
                "required": ["app_name"],
            },
        ),
        types.Tool(
            name="close_app",
            description="Close a macOS application by name.",
            inputSchema={
                "type": "object",
                "properties": {
                    "app_name": {"type": "string", "description": "Application name to close"},
                },
                "required": ["app_name"],
            },
        ),
        types.Tool(
            name="system_info",
            description="Get macOS system information (CPU, memory, disk, battery, macOS version).",
            inputSchema={"type": "object", "properties": {}},
        ),
        types.Tool(
            name="clipboard_read",
            description="Read the current clipboard content.",
            inputSchema={"type": "object", "properties": {}},
        ),
        types.Tool(
            name="clipboard_write",
            description="Write text to the clipboard.",
            inputSchema={
                "type": "object",
                "properties": {
                    "text": {"type": "string", "description": "Text to copy to clipboard"},
                },
                "required": ["text"],
            },
        ),
        types.Tool(
            name="notification_send",
            description="Send a macOS notification.",
            inputSchema={
                "type": "object",
                "properties": {
                    "title": {"type": "string", "description": "Notification title"},
                    "message": {"type": "string", "description": "Notification body"},
                },
                "required": ["title", "message"],
            },
        ),
        types.Tool(
            name="calendar_manage",
            description="Manage Calendar events (list, create, search).",
            inputSchema={
                "type": "object",
                "properties": {
                    "action": {"type": "string", "enum": ["list", "create", "search"], "description": "Action to perform"},
                    "query": {"type": "string", "description": "Search query or event title"},
                    "date": {"type": "string", "description": "Date (YYYY-MM-DD) for list/create"},
                    "time": {"type": "string", "description": "Time (HH:MM) for create"},
                    "duration": {"type": "integer", "description": "Duration in minutes for create"},
                },
                "required": ["action"],
            },
        ),
        types.Tool(
            name="reminders_manage",
            description="Manage Reminders (list, create, complete).",
            inputSchema={
                "type": "object",
                "properties": {
                    "action": {"type": "string", "enum": ["list", "create", "complete"], "description": "Action"},
                    "title": {"type": "string", "description": "Reminder title"},
                    "list_name": {"type": "string", "description": "Reminders list name"},
                    "due_date": {"type": "string", "description": "Due date (YYYY-MM-DD)"},
                },
                "required": ["action"],
            },
        ),
        types.Tool(
            name="active_app",
            description="Get the currently active (frontmost) application.",
            inputSchema={"type": "object", "properties": {}},
        ),
    ]


@server.call_tool()
async def call_tool(name: str, arguments: dict) -> list[types.TextContent]:
    try:
        result = await _execute_tool(name, arguments)
        return [types.TextContent(type="text", text=result)]
    except Exception as e:
        return [types.TextContent(type="text", text=f"Error: {str(e)}")]


async def _execute_tool(name: str, args: dict) -> str:
    if name == "run_applescript":
        return await _run_applescript(args)
    elif name == "run_jxa":
        return await _run_jxa(args)
    elif name == "open_app":
        return await _run_shell_internal(f"open -a '{args['app_name']}'")
    elif name == "close_app":
        return await _run_applescript({"script": f'tell application "{args["app_name"]}" to quit'})
    elif name == "system_info":
        return await _system_info()
    elif name == "clipboard_read":
        return await _run_shell_internal("pbpaste")
    elif name == "clipboard_write":
        proc = await asyncio.create_subprocess_exec(
            "pbcopy", stdin=asyncio.subprocess.PIPE
        )
        await proc.communicate(input=args["text"].encode())
        return "Copied to clipboard"
    elif name == "notification_send":
        script = f'display notification "{args["message"]}" with title "{args["title"]}"'
        return await _run_applescript({"script": script})
    elif name == "calendar_manage":
        return await _calendar(args)
    elif name == "reminders_manage":
        return await _reminders(args)
    elif name == "active_app":
        return await _run_applescript({
            "script": 'tell application "System Events" to return name of first process whose frontmost is true'
        })
    else:
        return f"Unknown tool: {name}"


async def _run_shell_internal(cmd: str, cwd: str = None, timeout: int = 60) -> str:
    """Internal shell execution for macOS tools (not exposed as a tool)."""
    try:
        proc = await asyncio.create_subprocess_shell(
            cmd,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
            cwd=cwd,
        )
        stdout, stderr = await asyncio.wait_for(proc.communicate(), timeout=timeout)
        output = stdout.decode("utf-8", errors="replace")
        err = stderr.decode("utf-8", errors="replace")
        result = output
        if err:
            result += f"\nSTDERR:\n{err}"
        if proc.returncode != 0:
            result += f"\nExit code: {proc.returncode}"
        return result[:50000]
    except asyncio.TimeoutError:
        return f"Command timed out after {timeout}s"
    except Exception as e:
        return f"Shell error: {e}"


async def _run_applescript(args: dict) -> str:
    script = args["script"]
    try:
        proc = await asyncio.create_subprocess_exec(
            "osascript", "-e", script,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        stdout, stderr = await asyncio.wait_for(proc.communicate(), timeout=30)
        output = stdout.decode("utf-8", errors="replace").strip()
        err = stderr.decode("utf-8", errors="replace").strip()
        return output if output else (err or "OK")
    except asyncio.TimeoutError:
        return "AppleScript timed out"
    except Exception as e:
        return f"AppleScript error: {e}"


async def _run_jxa(args: dict) -> str:
    script = args["script"]
    try:
        proc = await asyncio.create_subprocess_exec(
            "osascript", "-l", "JavaScript", "-e", script,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        stdout, stderr = await asyncio.wait_for(proc.communicate(), timeout=30)
        output = stdout.decode("utf-8", errors="replace").strip()
        return output or "OK"
    except Exception as e:
        return f"JXA error: {e}"


async def _system_info() -> str:
    parts = []
    cpu = await _run_shell_internal("sysctl -n machdep.cpu.brand_string")
    parts.append(f"CPU: {cpu.strip()}")
    mem = await _run_shell_internal("sysctl -n hw.memsize")
    try:
        gb = int(mem.strip()) / (1024**3)
        parts.append(f"Memory: {gb:.0f} GB")
    except ValueError:
        pass
    disk = await _run_shell_internal("df -h / | tail -1")
    parts.append(f"Disk: {disk.strip()}")
    battery = await _run_shell_internal("pmset -g batt | grep -oP '\\d+%'")
    if battery.strip():
        parts.append(f"Battery: {battery.strip()}")
    version = await _run_shell_internal("sw_vers -productVersion")
    parts.append(f"macOS: {version.strip()}")
    return "\n".join(parts)


async def _calendar(args: dict) -> str:
    action = args["action"]
    if action == "list":
        date = args.get("date", "today")
        script = f'''
tell application "Calendar"
    set today to current date
    set output to ""
    repeat with cal in calendars
        set evts to (every event of cal whose start date >= today and start date < (today + 1 * days))
        repeat with evt in evts
            set output to output & (summary of evt) & " at " & (start date of evt as string) & "\\n"
        end repeat
    end repeat
    return output
end tell'''
        return await _run_applescript({"script": script})
    elif action == "create":
        title = args.get("query", "New Event")
        return await _run_applescript({"script": f'''
tell application "Calendar"
    tell calendar "Home"
        make new event with properties {{summary:"{title}", start date:current date, end date:(current date) + 60 * minutes}}
    end tell
end tell'''})
    return "Use action: list, create, or search"


async def _reminders(args: dict) -> str:
    action = args["action"]
    if action == "list":
        return await _run_applescript({"script": '''
tell application "Reminders"
    set output to ""
    repeat with r in (reminders whose completed is false)
        set output to output & (name of r) & "\\n"
    end repeat
    return output
end tell'''})
    elif action == "create":
        title = args.get("title", "New Reminder")
        return await _run_applescript({"script": f'''
tell application "Reminders"
    tell list "Reminders"
        make new reminder with properties {{name:"{title}"}}
    end tell
end tell'''})
    return "Use action: list, create, or complete"


async def main():
    async with stdio_server() as (read_stream, write_stream):
        await server.run(read_stream, write_stream, server.create_initialization_options())


if __name__ == "__main__":
    asyncio.run(main())
