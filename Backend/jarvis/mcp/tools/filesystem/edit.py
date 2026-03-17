"""Edit file tool — diff-based search/replace editing."""

from __future__ import annotations

import logging
from pathlib import Path
from typing import Any

from jarvis.config.constants import CATEGORY_FILESYSTEM
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.filesystem.edit")


class EditFileTool(Tool):
    """Edit a file by replacing exactly one occurrence of a string."""

    name = "edit_file"
    description = (
        "Replace exactly one occurrence of old_str with new_str in a file. "
        "The old_str must match exactly one location in the file. "
        "Use for precise, surgical edits to existing files."
    )
    parameters = {
        "type": "object",
        "properties": {
            "path": {
                "type": "string",
                "description": "Absolute or relative path to the file to edit.",
            },
            "old_str": {
                "type": "string",
                "description": "The exact string to find and replace. Must match exactly once.",
            },
            "new_str": {
                "type": "string",
                "description": "The replacement string.",
            },
        },
        "required": ["path", "old_str", "new_str"],
    }
    category = CATEGORY_FILESYSTEM
    permission = PermissionLevel.MODERATE
    creates_checkpoint = True

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        path_str = args.get("path", "")
        old_str = args.get("old_str", "")
        new_str = args.get("new_str", "")

        if not path_str:
            return ToolResult(output="", success=False, error="path is required")
        if not old_str:
            return ToolResult(output="", success=False, error="old_str is required")

        file_path = Path(path_str).expanduser()
        if not file_path.is_absolute() and ctx.working_directory:
            file_path = Path(ctx.working_directory) / file_path

        if not file_path.exists():
            return ToolResult(output="", success=False, error=f"File not found: {file_path}")
        if not file_path.is_file():
            return ToolResult(output="", success=False, error=f"Not a file: {file_path}")

        try:
            content = file_path.read_text(encoding="utf-8")
        except OSError as e:
            return ToolResult(output="", success=False, error=f"Cannot read file: {e}")

        count = content.count(old_str)
        if count == 0:
            # Provide helpful context for debugging
            snippet = old_str[:80].replace("\n", "\\n")
            return ToolResult(
                output="",
                success=False,
                error=f"old_str not found in {file_path}. Searched for: {snippet!r}",
            )
        if count > 1:
            return ToolResult(
                output="",
                success=False,
                error=(
                    f"old_str matches {count} locations in {file_path}. "
                    "It must match exactly one. Add more context to make it unique."
                ),
            )

        new_content = content.replace(old_str, new_str, 1)

        try:
            file_path.write_text(new_content, encoding="utf-8")
        except OSError as e:
            return ToolResult(output="", success=False, error=f"Failed to write file: {e}")

        # Show context around the edit
        old_lines = old_str.count("\n") + 1
        new_lines = new_str.count("\n") + 1
        return ToolResult(
            output=(
                f"Edited {file_path}: replaced {old_lines} line(s) with {new_lines} line(s)."
            ),
            success=True,
            metadata={"path": str(file_path), "old_lines": old_lines, "new_lines": new_lines},
        )
