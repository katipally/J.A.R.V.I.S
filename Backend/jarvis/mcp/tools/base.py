"""Tool base class, registry, and permission system."""

from __future__ import annotations

import json
import logging
from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from enum import Enum
from collections.abc import Awaitable, Callable
from typing import Any

from jarvis.config.constants import PERMISSION_DANGEROUS, PERMISSION_MODERATE, PERMISSION_SAFE

logger = logging.getLogger("jarvis.tools")


class PermissionLevel(str, Enum):
    SAFE = PERMISSION_SAFE
    MODERATE = PERMISSION_MODERATE
    DANGEROUS = PERMISSION_DANGEROUS


@dataclass
class ToolResult:
    """Result from a tool execution."""

    output: str
    success: bool = True
    metadata: dict[str, Any] = field(default_factory=dict)
    error: str | None = None
    attachments: list[dict] | None = None  # For images, files, etc.

    def to_message(self) -> str:
        """Format as a message for the LLM."""
        if self.success:
            return self.output
        return f"Error: {self.error or self.output}"


ProgressCallback = Callable[
    [str, str, int | None], Awaitable[None]
]
"""Async callback: (tool_call_id, progress_message, percent | None) -> None."""


@dataclass
class ToolContext:
    """Context passed to tool execution."""

    conversation_id: str
    message_id: str | None = None
    call_id: str | None = None
    working_directory: str | None = None
    progress_callback: ProgressCallback | None = None

    async def report_progress(self, message: str, percent: int | None = None) -> None:
        """Report progress from within a tool execution."""
        if self.progress_callback and self.call_id:
            await self.progress_callback(self.call_id, message, percent)


class Tool(ABC):
    """Base class for all Jarvis tools."""

    name: str
    description: str
    parameters: dict  # JSON Schema for parameters
    category: str
    permission: PermissionLevel = PermissionLevel.SAFE
    creates_checkpoint: bool = False

    @abstractmethod
    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        """Execute the tool with given arguments."""
        ...

    def to_ollama_tool(self) -> dict:
        """Convert to Ollama tool format."""
        return {
            "type": "function",
            "function": {
                "name": self.name,
                "description": self.description,
                "parameters": self.parameters,
            },
        }

    def to_dict(self) -> dict:
        """Convert to dictionary for API responses."""
        return {
            "name": self.name,
            "description": self.description,
            "category": self.category,
            "permission": self.permission.value,
            "parameters": self.parameters,
        }


class ToolRegistry:
    """Registry of all available tools."""

    def __init__(self):
        self._tools: dict[str, Tool] = {}

    def register(self, tool: Tool) -> None:
        """Register a tool."""
        if tool.name in self._tools:
            logger.warning("Tool '%s' already registered, overwriting", tool.name)
        self._tools[tool.name] = tool
        logger.debug("Registered tool: %s", tool.name)

    def unregister(self, name: str) -> None:
        """Unregister a tool."""
        self._tools.pop(name, None)

    def get(self, name: str) -> Tool | None:
        """Get a tool by name."""
        return self._tools.get(name)

    def list_tools(self, category: str | None = None) -> list[Tool]:
        """List all tools, optionally filtered by category."""
        tools = list(self._tools.values())
        if category:
            tools = [t for t in tools if t.category == category]
        return sorted(tools, key=lambda t: t.name)

    def get_ollama_tools(self) -> list[dict]:
        """Get all tools in Ollama format."""
        return [t.to_ollama_tool() for t in self._tools.values()]

    @property
    def tool_count(self) -> int:
        return len(self._tools)


# Global registry instance
tool_registry = ToolRegistry()


def register_all_tools() -> None:
    """Register all built-in tools."""
    from jarvis.tools.filesystem import register_filesystem_tools
    from jarvis.tools.macos import register_macos_tools
    from jarvis.tools.macos_apps import register_macos_app_tools
    from jarvis.tools.screen import register_screen_tools
    from jarvis.tools.web import register_web_tools
    from jarvis.tools.coding import register_coding_tools
    from jarvis.tools.agent_tools import register_agent_tools

    register_filesystem_tools(tool_registry)
    register_macos_tools(tool_registry)
    register_macos_app_tools(tool_registry)
    register_screen_tools(tool_registry)
    register_web_tools(tool_registry)
    register_coding_tools(tool_registry)
    register_agent_tools(tool_registry)

    logger.info("Registered %d tools", tool_registry.tool_count)
