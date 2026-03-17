"""Web search tool using DuckDuckGo Lite (HTML scraping, no API key needed)."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_WEB
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.web.search")

_DDG_LITE_URL = "https://lite.duckduckgo.com/lite/"
_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
        "AppleWebKit/537.36 (KHTML, like Gecko) "
        "Chrome/125.0.0.0 Safari/537.36"
    ),
}


async def search_duckduckgo(query: str, max_results: int = 10) -> list[dict]:
    """Search DuckDuckGo Lite (HTML scraping, no API key needed).

    Returns a list of dicts with keys: title, url, snippet.
    """
    import httpx
    from bs4 import BeautifulSoup

    async with httpx.AsyncClient(timeout=15.0, follow_redirects=True) as client:
        resp = await client.post(
            _DDG_LITE_URL,
            data={"q": query},
            headers=_HEADERS,
        )
        resp.raise_for_status()

    soup = BeautifulSoup(resp.text, "html.parser")
    results: list[dict] = []

    # DuckDuckGo Lite renders results in table rows.
    # Result links have class "result-link"; the next <td> with class
    # "result-snippet" holds the description.
    for link_tag in soup.select("a.result-link"):
        title = link_tag.get_text(strip=True)
        url = link_tag.get("href", "")
        if not title or not url:
            continue

        # Walk to the snippet: it lives in a subsequent <td class="result-snippet">
        snippet = ""
        snippet_row = link_tag.find_parent("tr")
        if snippet_row:
            for sibling in snippet_row.find_next_siblings("tr", limit=3):
                td = sibling.find("td", class_="result-snippet")
                if td:
                    snippet = td.get_text(strip=True)
                    break

        results.append({"title": title, "url": url, "snippet": snippet})
        if len(results) >= max_results:
            break

    # Small courtesy delay to avoid hammering DDG
    await asyncio.sleep(0.25)
    return results


class WebSearchTool(Tool):
    name = "web_search"
    description = "Search the web using DuckDuckGo. Returns titles, URLs, and snippets."
    parameters = {
        "type": "object",
        "properties": {
            "query": {
                "type": "string",
                "description": "Search query.",
            },
            "max_results": {
                "type": "integer",
                "description": "Maximum results to return (default 10).",
            },
        },
        "required": ["query"],
    }
    category = CATEGORY_WEB
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        query = args["query"]
        max_results = args.get("max_results", 10)
        try:
            results = await search_duckduckgo(query, max_results)

            if not results:
                return ToolResult(output="No results found.")

            lines = []
            for i, r in enumerate(results, 1):
                title = r.get("title", "No title")
                url = r.get("url", "")
                snippet = r.get("snippet", "")
                lines.append(f"{i}. {title}\n   {url}\n   {snippet}")

            return ToolResult(output="\n\n".join(lines))
        except ImportError:
            return ToolResult(
                output="", success=False,
                error="httpx and beautifulsoup4 are required: pip install httpx beautifulsoup4",
            )
        except Exception as e:
            logger.exception("Web search error")
            return ToolResult(output="", success=False, error=str(e))
