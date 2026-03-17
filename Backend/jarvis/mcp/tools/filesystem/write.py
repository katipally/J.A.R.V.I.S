"""Write file tool."""

from __future__ import annotations

import logging
from pathlib import Path
from typing import Any

from jarvis.config.constants import CATEGORY_FILESYSTEM
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.filesystem.write")


class WriteFileTool(Tool):
    """Write or overwrite a file with the given content."""

    name = "write_file"
    description = (
        "Write content to a file, creating or overwriting it. "
        "Parent directories are created automatically."
    )
    parameters = {
        "type": "object",
        "properties": {
            "path": {
                "type": "string",
                "description": "Absolute or relative path to the file to write.",
            },
            "content": {
                "type": "string",
                "description": "Content to write to the file.",
            },
        },
        "required": ["path", "content"],
    }
    category = CATEGORY_FILESYSTEM
    permission = PermissionLevel.MODERATE
    creates_checkpoint = True

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        path_str = args.get("path", "")
        content = args.get("content", "")

        if not path_str:
            return ToolResult(output="", success=False, error="path is required")

        file_path = Path(path_str).expanduser()
        if not file_path.is_absolute() and ctx.working_directory:
            file_path = Path(ctx.working_directory) / file_path

        try:
            file_path.parent.mkdir(parents=True, exist_ok=True)
            file_path.write_text(content, encoding="utf-8")
        except OSError as e:
            return ToolResult(output="", success=False, error=f"Failed to write file: {e}")

        lines = content.count("\n") + (1 if content and not content.endswith("\n") else 0)
        return ToolResult(
            output=f"Wrote {len(content):,} bytes ({lines} lines) to {file_path}",
            success=True,
            metadata={"path": str(file_path), "bytes": len(content), "lines": lines},
        )
