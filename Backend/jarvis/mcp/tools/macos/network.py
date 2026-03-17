"""Network utility tools — ping, DNS, Wi-Fi, IP info."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.network")


async def _run_cmd(*args: str, timeout: int = 15) -> tuple[int, str, str]:
    proc = await asyncio.create_subprocess_exec(
        *args,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    try:
        stdout, stderr = await asyncio.wait_for(
            proc.communicate(), timeout=timeout,
        )
    except asyncio.TimeoutError:
        proc.kill()
        return 1, "", "Command timed out"
    return proc.returncode, stdout.decode().strip(), stderr.decode().strip()


class NetworkToolsTool(Tool):
    name = "network_tools"
    description = (
        "Network utilities: ping, DNS lookup, Wi-Fi status/list, "
        "speed test, and IP info."
    )
    parameters = {
        "type": "object",
        "properties": {
            "action": {
                "type": "string",
                "enum": [
                    "ping", "dns", "wifi_status", "wifi_list",
                    "speed_test", "ip_info",
                ],
                "description": "Network action to perform.",
            },
            "host": {
                "type": "string",
                "description": "Hostname or IP for ping/dns actions.",
            },
            "count": {
                "type": "integer",
                "description": "Number of pings (default 4).",
                "default": 4,
            },
        },
        "required": ["action"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        action = args["action"]
        try:
            if action == "ping":
                return await self._ping(args)
            elif action == "dns":
                return await self._dns(args)
            elif action == "wifi_status":
                return await self._wifi_status()
            elif action == "wifi_list":
                return await self._wifi_list()
            elif action == "speed_test":
                return await self._speed_test()
            elif action == "ip_info":
                return await self._ip_info()
            else:
                return ToolResult(output=f"Unknown action: {action}", success=False)
        except Exception as e:
            logger.exception("Network tool error")
            return ToolResult(output="", success=False, error=str(e))

    async def _ping(self, args: dict[str, Any]) -> ToolResult:
        host = args.get("host", "8.8.8.8")
        count = str(args.get("count", 4))
        rc, out, err = await _run_cmd("ping", "-c", count, host, timeout=30)
        if rc != 0:
            return ToolResult(output=err or out, success=False, error=err)
        return ToolResult(output=out)

    async def _dns(self, args: dict[str, Any]) -> ToolResult:
        host = args.get("host", "")
        if not host:
            return ToolResult(output="", success=False, error="'host' is required for DNS lookup.")
        rc, out, err = await _run_cmd("dig", "+short", host)
        if rc != 0:
            # Fall back to nslookup
            rc, out, err = await _run_cmd("nslookup", host)
        if rc != 0:
            return ToolResult(output=err or out, success=False, error=err)
        return ToolResult(output=out)

    async def _wifi_status(self) -> ToolResult:
        rc, out, err = await _run_cmd(
            "networksetup", "-getairportnetwork", "en0",
        )
        if rc != 0:
            return ToolResult(output=err or out, success=False, error=err)
        # Also get IP address
        rc2, ip_out, _ = await _run_cmd("ipconfig", "getifaddr", "en0")
        result = out
        if rc2 == 0 and ip_out:
            result += f"\nIP Address: {ip_out}"
        return ToolResult(output=result)

    async def _wifi_list(self) -> ToolResult:
        rc, out, err = await _run_cmd(
            "/System/Library/PrivateFrameworks/Apple80211.framework/"
            "Versions/Current/Resources/airport", "-s",
        )
        if rc != 0:
            # Fallback: try networksetup
            rc, out, err = await _run_cmd(
                "networksetup", "-listpreferredwirelessnetworks", "en0",
            )
        if rc != 0:
            return ToolResult(output=err or out, success=False, error=err)
        return ToolResult(output=out)

    async def _speed_test(self) -> ToolResult:
        # Simple speed estimate using curl to a known endpoint
        rc, out, err = await _run_cmd(
            "curl", "-o", "/dev/null", "-w",
            "Download Speed: %{speed_download} bytes/sec\n"
            "Time Total: %{time_total}s\n"
            "Size: %{size_download} bytes",
            "-s", "https://speed.cloudflare.com/__down?bytes=10000000",
            timeout=30,
        )
        if rc != 0:
            return ToolResult(
                output="", success=False,
                error=err or "Speed test failed. Check internet connection.",
            )
        return ToolResult(output=out)

    async def _ip_info(self) -> ToolResult:
        results = []
        # Local IP
        rc, out, _ = await _run_cmd("ipconfig", "getifaddr", "en0")
        if rc == 0:
            results.append(f"Local IP (en0): {out}")
        # Public IP
        rc, out, _ = await _run_cmd(
            "curl", "-s", "--max-time", "5", "https://ifconfig.me",
        )
        if rc == 0 and out:
            results.append(f"Public IP: {out}")
        # DNS servers
        rc, out, _ = await _run_cmd("scutil", "--dns")
        if rc == 0:
            dns_lines = [
                l.strip() for l in out.splitlines()
                if "nameserver" in l
            ][:5]
            if dns_lines:
                results.append("DNS Servers:\n  " + "\n  ".join(dns_lines))
        return ToolResult(output="\n".join(results) or "Could not retrieve IP info.")
