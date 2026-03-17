"""Spotlight search via mdfind CLI."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_MACOS
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.macos.spotlight")


class SpotlightSearchTool(Tool):
    name = "spotlight_search"
    description = "Search for files and content using macOS Spotlight (mdfind)."
    parameters = {
        "type": "object",
        "properties": {
            "query": {
                "type": "string",
                "description": "Spotlight search query.",
            },
            "max_results": {
                "type": "integer",
                "description": "Maximum number of results to return (default 20).",
                "default": 20,
            },
        },
        "required": ["query"],
    }
    category = CATEGORY_MACOS
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        query = args["query"]
        max_results = args.get("max_results", 20)
        try:
            proc = await asyncio.create_subprocess_exec(
                "mdfind", query,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            stdout, stderr = await proc.communicate()
            out = stdout.decode().strip()
            err = stderr.decode().strip()
            if proc.returncode != 0:
                return ToolResult(output="", success=False, error=err)
            lines = out.splitlines()[:max_results] if out else []
            result = "\n".join(lines)
            return ToolResult(
                output=result or "No results found.",
                metadata={"count": len(lines)},
            )
        except Exception as e:
            logger.exception("Spotlight search error")
            return ToolResult(output="", success=False, error=str(e))
