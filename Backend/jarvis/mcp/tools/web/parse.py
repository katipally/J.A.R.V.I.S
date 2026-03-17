"""Web parse tool — convert HTML to clean markdown."""

from __future__ import annotations

import logging
from typing import Any

from jarvis.config.constants import CATEGORY_WEB
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.web.parse")


class WebParseTool(Tool):
    name = "web_parse"
    description = "Parse HTML content or a URL into clean markdown text."
    parameters = {
        "type": "object",
        "properties": {
            "url": {
                "type": "string",
                "description": "URL to fetch and parse.",
            },
            "html": {
                "type": "string",
                "description": "Raw HTML string to parse (used if url is not provided).",
            },
        },
    }
    category = CATEGORY_WEB
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        url = args.get("url", "")
        html = args.get("html", "")
        try:
            if url and not html:
                import httpx

                async with httpx.AsyncClient(timeout=20, follow_redirects=True) as client:
                    resp = await client.get(url)
                    resp.raise_for_status()
                html = resp.text
            if not html:
                return ToolResult(
                    output="", success=False,
                    error="Provide either 'url' or 'html' parameter.",
                )

            from bs4 import BeautifulSoup
            from markdownify import markdownify as md

            soup = BeautifulSoup(html, "html.parser")
            # Remove script/style tags
            for tag in soup(["script", "style", "nav", "footer", "header"]):
                tag.decompose()
            clean_html = str(soup)
            markdown = md(clean_html, heading_style="ATX", strip=["img"])
            # Clean up excessive whitespace
            lines = [line.strip() for line in markdown.splitlines()]
            markdown = "\n".join(line for line in lines if line)

            return ToolResult(output=markdown[:10000])
        except ImportError as exc:
            return ToolResult(
                output="", success=False,
                error=f"Missing dependency: {exc}. Install beautifulsoup4 and markdownify.",
            )
        except Exception as e:
            logger.exception("Web parse error")
            return ToolResult(output="", success=False, error=str(e))
