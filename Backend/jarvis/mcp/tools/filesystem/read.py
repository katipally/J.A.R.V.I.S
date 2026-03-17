"""Read file tool."""

from __future__ import annotations

import logging
from pathlib import Path
from typing import Any

from jarvis.config.constants import CATEGORY_FILESYSTEM
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.filesystem.read")

MAX_FILE_SIZE = 1_000_000  # 1 MB
MAX_LINES_OUTPUT = 2000


class ReadFileTool(Tool):
    """Read the contents of a file."""

    name = "read_file"
    description = (
        "Read the contents of a file. Supports optional line range. "
        "Detects binary files and handles encoding errors gracefully."
    )
    parameters = {
        "type": "object",
        "properties": {
            "path": {
                "type": "string",
                "description": "Absolute or relative path to the file to read.",
            },
            "start_line": {
                "type": "integer",
                "description": "First line to read (1-indexed). Optional.",
            },
            "end_line": {
                "type": "integer",
                "description": "Last line to read (1-indexed, inclusive). Optional.",
            },
        },
        "required": ["path"],
    }
    category = CATEGORY_FILESYSTEM
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        path_str = args.get("path", "")
        start_line = args.get("start_line")
        end_line = args.get("end_line")

        if not path_str:
            return ToolResult(output="", success=False, error="path is required")

        file_path = Path(path_str).expanduser()
        if not file_path.is_absolute() and ctx.working_directory:
            file_path = Path(ctx.working_directory) / file_path

        if not file_path.exists():
            return ToolResult(output="", success=False, error=f"File not found: {file_path}")
        if not file_path.is_file():
            return ToolResult(output="", success=False, error=f"Not a file: {file_path}")

        # Check file size
        file_size = file_path.stat().st_size
        if file_size > MAX_FILE_SIZE:
            return ToolResult(
                output="",
                success=False,
                error=f"File too large ({file_size:,} bytes). Max is {MAX_FILE_SIZE:,} bytes.",
            )

        # Detect binary files
        try:
            with open(file_path, "rb") as f:
                chunk = f.read(8192)
                if b"\x00" in chunk:
                    return ToolResult(
                        output=f"Binary file detected: {file_path} ({file_size:,} bytes)",
                        success=True,
                        metadata={"binary": True, "size": file_size},
                    )
        except OSError as e:
            return ToolResult(output="", success=False, error=f"Cannot read file: {e}")

        # Read text content
        try:
            content = file_path.read_text(encoding="utf-8", errors="replace")
        except OSError as e:
            return ToolResult(output="", success=False, error=f"Cannot read file: {e}")

        lines = content.splitlines(keepends=True)
        total_lines = len(lines)

        # Apply line range
        if start_line is not None or end_line is not None:
            s = max((start_line or 1) - 1, 0)
            e = min(end_line or total_lines, total_lines)
            lines = lines[s:e]
            # Add line numbers
            numbered = []
            for i, line in enumerate(lines, start=s + 1):
                numbered.append(f"{i:>6}  {line}")
            output = "".join(numbered)
        else:
            # Truncate if too many lines
            truncated = False
            if len(lines) > MAX_LINES_OUTPUT:
                lines = lines[:MAX_LINES_OUTPUT]
                truncated = True
            numbered = []
            for i, line in enumerate(lines, start=1):
                numbered.append(f"{i:>6}  {line}")
            output = "".join(numbered)
            if truncated:
                output += f"\n... (truncated, showing {MAX_LINES_OUTPUT} of {total_lines} lines)"

        return ToolResult(
            output=output,
            success=True,
            metadata={"path": str(file_path), "total_lines": total_lines},
        )
