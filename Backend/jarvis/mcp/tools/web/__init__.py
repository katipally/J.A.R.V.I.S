"""Web tools — search, fetch, parse."""

from jarvis.tools.base import ToolRegistry


def register_web_tools(registry: ToolRegistry) -> None:
    from jarvis.tools.web.fetch import WebFetchTool
    from jarvis.tools.web.parse import WebParseTool
    from jarvis.tools.web.search import WebSearchTool

    registry.register(WebSearchTool())
    registry.register(WebFetchTool())
    registry.register(WebParseTool())