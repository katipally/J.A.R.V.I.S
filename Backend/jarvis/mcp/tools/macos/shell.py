"""Run shell commands via asyncio subprocess."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.shell")


class RunShellTool(Tool):
    name = "run_shell"
    description = "Execute a shell command and return stdout and stderr."
    parameters = {
        "type": "object",
        "properties": {
            "command": {
                "type": "string",
                "description": "The shell command to execute.",
            },
            "working_directory": {
                "type": "string",
                "description": "Working directory for the command (optional).",
            },
            "timeout": {
                "type": "integer",
                "description": "Timeout in seconds (default 30).",
                "default": 30,
            },
        },
        "required": ["command"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.DANGEROUS

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        command = args["command"]
        cwd = args.get("working_directory") or ctx.working_directory
        timeout = args.get("timeout", 30)
        try:
            proc = await asyncio.create_subprocess_shell(
                command,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
                cwd=cwd,
            )
            stdout, stderr = await asyncio.wait_for(
                proc.communicate(), timeout=timeout,
            )
            out = stdout.decode().strip()
            err = stderr.decode().strip()
            combined = out
            if err:
                combined = f"{out}\n[stderr]\n{err}" if out else err
            if proc.returncode != 0:
                return ToolResult(
                    output=combined, success=False,
                    error=f"Exit code {proc.returncode}",
                    metadata={"exit_code": proc.returncode},
                )
            return ToolResult(output=combined, metadata={"exit_code": 0})
        except asyncio.TimeoutError:
            logger.warning("Shell command timed out after %ds: %s", timeout, command)
            return ToolResult(
                output="", success=False,
                error=f"Command timed out after {timeout} seconds.",
            )
        except Exception as e:
            logger.exception("Shell execution error")
            return ToolResult(output="", success=False, error=str(e))
