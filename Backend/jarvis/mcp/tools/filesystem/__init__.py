"""Filesystem tools for Jarvis."""

from __future__ import annotations

from jarvis.tools.base import ToolRegistry


def register_filesystem_tools(registry: ToolRegistry) -> None:
    """Register all filesystem tools."""
    from jarvis.tools.filesystem.read import ReadFileTool
    from jarvis.tools.filesystem.write import WriteFileTool
    from jarvis.tools.filesystem.edit import EditFileTool
    from jarvis.tools.filesystem.create import CreateFileTool
    from jarvis.tools.filesystem.delete import DeleteFileTool
    from jarvis.tools.filesystem.move_copy import CopyFileTool, MoveFileTool
    from jarvis.tools.filesystem.search import FileInfoTool, GlobFilesTool, GrepContentTool
    from jarvis.tools.filesystem.list_dir import ListDirectoryTool

    tools = [
        ReadFileTool(),
        WriteFileTool(),
        EditFileTool(),
        CreateFileTool(),
        DeleteFileTool(),
        MoveFileTool(),
        CopyFileTool(),
        GlobFilesTool(),
        GrepContentTool(),
        FileInfoTool(),
        ListDirectoryTool(),
    ]
    for tool in tools:
        registry.register(tool)