"""Web fetch tool — retrieve page content via httpx."""

from __future__ import annotations

import logging
from typing import Any

from jarvis.config.constants import CATEGORY_WEB
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.web.fetch")


class WebFetchTool(Tool):
    name = "web_fetch"
    description = "Fetch a web page and return its content (text or HTML)."
    parameters = {
        "type": "object",
        "properties": {
            "url": {
                "type": "string",
                "description": "URL to fetch.",
            },
            "max_length": {
                "type": "integer",
                "description": "Maximum content length to return (default 5000).",
            },
        },
        "required": ["url"],
    }
    category = CATEGORY_WEB
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        url = args["url"]
        max_length = args.get("max_length", 5000)
        try:
            import httpx

            async with httpx.AsyncClient(timeout=20, follow_redirects=True) as client:
                resp = await client.get(url)
                resp.raise_for_status()

            content = resp.text[:max_length]
            return ToolResult(
                output=content,
                metadata={"url": url, "status_code": resp.status_code, "truncated": len(resp.text) > max_length},
            )
        except ImportError:
            return ToolResult(
                output="", success=False,
                error="httpx is required: pip install httpx",
            )
        except Exception as e:
            logger.exception("Web fetch error")
            return ToolResult(output="", success=False, error=str(e))
