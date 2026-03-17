"""Delete file tool."""

from __future__ import annotations

import logging
from pathlib import Path
from typing import Any

from jarvis.config.constants import CATEGORY_FILESYSTEM
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.filesystem.delete")


class DeleteFileTool(Tool):
    """Delete a file."""

    name = "delete_file"
    description = "Delete a file from the filesystem."
    parameters = {
        "type": "object",
        "properties": {
            "path": {
                "type": "string",
                "description": "Absolute or relative path to the file to delete.",
            },
        },
        "required": ["path"],
    }
    category = CATEGORY_FILESYSTEM
    permission = PermissionLevel.DANGEROUS
    creates_checkpoint = True

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        path_str = args.get("path", "")

        if not path_str:
            return ToolResult(output="", success=False, error="path is required")

        file_path = Path(path_str).expanduser()
        if not file_path.is_absolute() and ctx.working_directory:
            file_path = Path(ctx.working_directory) / file_path

        if not file_path.exists():
            return ToolResult(output="", success=False, error=f"File not found: {file_path}")
        if not file_path.is_file():
            return ToolResult(output="", success=False, error=f"Not a file: {file_path}")

        try:
            size = file_path.stat().st_size
            file_path.unlink()
        except OSError as e:
            return ToolResult(output="", success=False, error=f"Failed to delete file: {e}")

        return ToolResult(
            output=f"Deleted {file_path} ({size:,} bytes)",
            success=True,
            metadata={"path": str(file_path), "size": size},
        )
