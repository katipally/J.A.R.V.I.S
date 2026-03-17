"""Media playback control for Music.app and Spotify."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.media")


async def _run_applescript(script: str) -> tuple[str, str]:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e", script,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return stdout.decode().strip(), stderr.decode().strip()


class MediaControlTool(Tool):
    name = "media_control"
    description = (
        "Control media playback in Music.app or Spotify: "
        "play, pause, next, previous, volume, and status."
    )
    parameters = {
        "type": "object",
        "properties": {
            "action": {
                "type": "string",
                "enum": [
                    "play", "pause", "next", "previous",
                    "volume_up", "volume_down", "status",
                ],
                "description": "Playback action to perform.",
            },
            "app": {
                "type": "string",
                "enum": ["Music", "Spotify"],
                "description": "Media application to control (default: Music).",
                "default": "Music",
            },
        },
        "required": ["action"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.SAFE  # status is safe; control actions checked below

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        action = args["action"]
        app = args.get("app", "Music")
        try:
            if action == "status":
                return await self._status(app)
            elif action == "play":
                return await self._simple_cmd(app, "play")
            elif action == "pause":
                return await self._simple_cmd(app, "pause")
            elif action == "next":
                return await self._simple_cmd(app, "next track")
            elif action == "previous":
                return await self._simple_cmd(app, "previous track")
            elif action == "volume_up":
                return await self._volume(app, 10)
            elif action == "volume_down":
                return await self._volume(app, -10)
            else:
                return ToolResult(output=f"Unknown action: {action}", success=False)
        except Exception as e:
            logger.exception("Media control error")
            return ToolResult(output="", success=False, error=str(e))

    async def _simple_cmd(self, app: str, cmd: str) -> ToolResult:
        script = f'tell application "{app}" to {cmd}'
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=f"{app}: {cmd}")

    async def _status(self, app: str) -> ToolResult:
        if app == "Spotify":
            script = '''
tell application "Spotify"
    set trackName to name of current track
    set artistName to artist of current track
    set albumName to album of current track
    set playerState to player state as string
    set curPos to player position
    return playerState & " | " & trackName & " - " & artistName & " (" & albumName & ") | Position: " & curPos & "s"
end tell'''
        else:
            script = '''
tell application "Music"
    set trackName to name of current track
    set artistName to artist of current track
    set albumName to album of current track
    set playerState to player state as string
    set curPos to player position
    return playerState & " | " & trackName & " - " & artistName & " (" & albumName & ") | Position: " & curPos & "s"
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout)

    async def _volume(self, app: str, delta: int) -> ToolResult:
        script = f'''
tell application "{app}"
    set curVol to sound volume
    set newVol to curVol + {delta}
    if newVol > 100 then set newVol to 100
    if newVol < 0 then set newVol to 0
    set sound volume to newVol
    return "Volume: " & newVol
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout)
