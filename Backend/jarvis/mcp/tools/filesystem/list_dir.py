"""List directory tool."""

from __future__ import annotations

import logging
from pathlib import Path
from typing import Any

from jarvis.config.constants import CATEGORY_FILESYSTEM
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.filesystem.list_dir")

MAX_ENTRIES = 2000


class ListDirectoryTool(Tool):
    """List directory contents."""

    name = "list_directory"
    description = (
        "List files and directories in a given path. "
        "Supports recursive listing with configurable depth."
    )
    parameters = {
        "type": "object",
        "properties": {
            "path": {
                "type": "string",
                "description": "Path to the directory to list.",
            },
            "recursive": {
                "type": "boolean",
                "description": "List recursively. Default: false.",
            },
            "max_depth": {
                "type": "integer",
                "description": "Maximum depth for recursive listing. Default: 2.",
            },
        },
        "required": ["path"],
    }
    category = CATEGORY_FILESYSTEM
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        path_str = args.get("path", "")
        recursive = args.get("recursive", False)
        max_depth = args.get("max_depth", 2)

        if not path_str:
            return ToolResult(output="", success=False, error="path is required")

        dir_path = Path(path_str).expanduser()
        if not dir_path.is_absolute() and ctx.working_directory:
            dir_path = Path(ctx.working_directory) / dir_path

        if not dir_path.exists():
            return ToolResult(output="", success=False, error=f"Directory not found: {dir_path}")
        if not dir_path.is_dir():
            return ToolResult(output="", success=False, error=f"Not a directory: {dir_path}")

        entries: list[str] = []

        if recursive:
            self._walk(dir_path, dir_path, entries, 0, max_depth)
        else:
            try:
                for item in sorted(dir_path.iterdir()):
                    if item.name.startswith("."):
                        continue
                    suffix = "/" if item.is_dir() else ""
                    entries.append(f"{item.name}{suffix}")
            except PermissionError as e:
                return ToolResult(output="", success=False, error=f"Permission denied: {e}")

        truncated = len(entries) > MAX_ENTRIES
        if truncated:
            entries = entries[:MAX_ENTRIES]

        if not entries:
            return ToolResult(
                output=f"Directory is empty: {dir_path}",
                success=True,
                metadata={"count": 0},
            )

        output = "\n".join(entries)
        if truncated:
            output += f"\n... (truncated at {MAX_ENTRIES} entries)"

        return ToolResult(
            output=output,
            success=True,
            metadata={"count": len(entries), "truncated": truncated},
        )

    def _walk(
        self,
        base: Path,
        current: Path,
        entries: list[str],
        depth: int,
        max_depth: int,
    ) -> None:
        if depth > max_depth or len(entries) >= MAX_ENTRIES:
            return
        try:
            items = sorted(current.iterdir())
        except PermissionError:
            return

        for item in items:
            if item.name.startswith("."):
                continue
            rel = item.relative_to(base)
            suffix = "/" if item.is_dir() else ""
            indent = "  " * depth
            entries.append(f"{indent}{rel.name}{suffix}")
            if item.is_dir() and len(entries) < MAX_ENTRIES:
                self._walk(base, item, entries, depth + 1, max_depth)
