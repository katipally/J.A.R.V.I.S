"""System settings and system info tools."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.system")


async def _run_cmd(*args: str) -> tuple[int, str, str]:
    proc = await asyncio.create_subprocess_exec(
        *args,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return proc.returncode, stdout.decode().strip(), stderr.decode().strip()


async def _run_applescript(script: str) -> tuple[str, str]:
    _, stdout, stderr = await _run_cmd("osascript", "-e", script)
    return stdout, stderr


class SystemSettingsTool(Tool):
    name = "system_settings"
    description = (
        "Toggle macOS system settings: Wi-Fi, Bluetooth, volume, "
        "brightness, or Dark Mode."
    )
    parameters = {
        "type": "object",
        "properties": {
            "setting": {
                "type": "string",
                "enum": [
                    "wifi_on", "wifi_off",
                    "bluetooth_on", "bluetooth_off",
                    "volume_up", "volume_down", "volume_set", "volume_mute",
                    "brightness_up", "brightness_down",
                    "dark_mode_on", "dark_mode_off", "dark_mode_toggle",
                ],
                "description": "System setting to change.",
            },
            "value": {
                "type": "integer",
                "description": "Value for volume_set (0-100).",
            },
        },
        "required": ["setting"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.DANGEROUS

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        setting = args["setting"]
        value = args.get("value")
        try:
            if setting == "wifi_on":
                rc, out, err = await _run_cmd("networksetup", "-setairportpower", "en0", "on")
                return self._cmd_result(rc, "Wi-Fi enabled", err)
            elif setting == "wifi_off":
                rc, out, err = await _run_cmd("networksetup", "-setairportpower", "en0", "off")
                return self._cmd_result(rc, "Wi-Fi disabled", err)
            elif setting == "bluetooth_on":
                return await self._bluetooth("on")
            elif setting == "bluetooth_off":
                return await self._bluetooth("off")
            elif setting == "volume_up":
                return await self._volume_adjust(10)
            elif setting == "volume_down":
                return await self._volume_adjust(-10)
            elif setting == "volume_set":
                return await self._volume_set(value if value is not None else 50)
            elif setting == "volume_mute":
                return await self._volume_mute()
            elif setting == "brightness_up":
                return await self._brightness_adjust(0.1)
            elif setting == "brightness_down":
                return await self._brightness_adjust(-0.1)
            elif setting == "dark_mode_on":
                return await self._dark_mode(True)
            elif setting == "dark_mode_off":
                return await self._dark_mode(False)
            elif setting == "dark_mode_toggle":
                return await self._dark_mode_toggle()
            else:
                return ToolResult(output=f"Unknown setting: {setting}", success=False)
        except Exception as e:
            logger.exception("System settings error")
            return ToolResult(output="", success=False, error=str(e))

    def _cmd_result(self, rc: int, success_msg: str, err: str) -> ToolResult:
        if rc != 0:
            return ToolResult(output="", success=False, error=err)
        return ToolResult(output=success_msg)

    async def _bluetooth(self, state: str) -> ToolResult:
        script = f'''
tell application "System Events"
    tell application "System Preferences"
        reveal pane "com.apple.preferences.Bluetooth"
    end tell
end tell'''
        # Use defaults as a more reliable approach
        val = "1" if state == "on" else "0"
        rc, out, err = await _run_cmd(
            "defaults", "write", "/Library/Preferences/com.apple.Bluetooth",
            "ControllerPowerState", "-int", val,
        )
        return self._cmd_result(rc, f"Bluetooth {state}", err)

    async def _volume_adjust(self, delta: int) -> ToolResult:
        script = f'''
set curVol to output volume of (get volume settings)
set newVol to curVol + {delta}
if newVol > 100 then set newVol to 100
if newVol < 0 then set newVol to 0
set volume output volume newVol
return "Volume set to " & newVol'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout)

    async def _volume_set(self, level: int) -> ToolResult:
        level = max(0, min(100, level))
        script = f'''
set volume output volume {level}
return "Volume set to {level}"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or f"Volume set to {level}")

    async def _volume_mute(self) -> ToolResult:
        script = '''
set volume output muted true
return "Volume muted"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "Volume muted")

    async def _brightness_adjust(self, delta: float) -> ToolResult:
        script = f'''
tell application "System Events"
    key code {144 if delta > 0 else 145}
end tell
return "Brightness adjusted"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "Brightness adjusted")

    async def _dark_mode(self, enable: bool) -> ToolResult:
        val = "true" if enable else "false"
        script = f'''
tell application "System Events"
    tell appearance preferences
        set dark mode to {val}
    end tell
end tell
return "Dark mode {'enabled' if enable else 'disabled'}"'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or f"Dark mode {'enabled' if enable else 'disabled'}")

    async def _dark_mode_toggle(self) -> ToolResult:
        script = '''
tell application "System Events"
    tell appearance preferences
        set dark mode to not dark mode
        return "Dark mode toggled to " & dark mode
    end tell
end tell'''
        stdout, stderr = await _run_applescript(script)
        if stderr and not stdout:
            return ToolResult(output="", success=False, error=stderr)
        return ToolResult(output=stdout or "Dark mode toggled")


class SystemInfoTool(Tool):
    name = "system_info"
    description = "Get macOS system information: CPU, memory, disk usage, and more."
    parameters = {
        "type": "object",
        "properties": {
            "info_type": {
                "type": "string",
                "enum": ["cpu", "memory", "disk", "battery", "uptime", "all"],
                "description": "Type of system info to retrieve (default: all).",
                "default": "all",
            },
        },
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        info_type = args.get("info_type", "all")
        try:
            results = []
            if info_type in ("cpu", "all"):
                rc, out, _ = await _run_cmd("sysctl", "-n", "machdep.cpu.brand_string")
                rc2, load, _ = await _run_cmd("sysctl", "-n", "vm.loadavg")
                results.append(f"CPU: {out}\nLoad average: {load}")

            if info_type in ("memory", "all"):
                rc, out, _ = await _run_cmd("vm_stat")
                results.append(f"Memory:\n{out}")

            if info_type in ("disk", "all"):
                rc, out, _ = await _run_cmd("df", "-h", "/")
                results.append(f"Disk:\n{out}")

            if info_type in ("battery", "all"):
                rc, out, _ = await _run_cmd("pmset", "-g", "batt")
                results.append(f"Battery:\n{out}")

            if info_type in ("uptime", "all"):
                rc, out, _ = await _run_cmd("uptime")
                results.append(f"Uptime: {out}")

            return ToolResult(output="\n\n".join(results))
        except Exception as e:
            logger.exception("System info error")
            return ToolResult(output="", success=False, error=str(e))
