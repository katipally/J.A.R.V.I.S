"""Move and copy file tools."""

from __future__ import annotations

import logging
import shutil
from pathlib import Path
from typing import Any

from jarvis.config.constants import CATEGORY_FILESYSTEM
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.filesystem.move_copy")


def _resolve_path(path_str: str, working_dir: str | None) -> Path:
    p = Path(path_str).expanduser()
    if not p.is_absolute() and working_dir:
        p = Path(working_dir) / p
    return p


class MoveFileTool(Tool):
    """Move or rename a file."""

    name = "move_file"
    description = "Move or rename a file from source to destination."
    parameters = {
        "type": "object",
        "properties": {
            "source": {
                "type": "string",
                "description": "Source file path.",
            },
            "destination": {
                "type": "string",
                "description": "Destination file path.",
            },
        },
        "required": ["source", "destination"],
    }
    category = CATEGORY_FILESYSTEM
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        source_str = args.get("source", "")
        dest_str = args.get("destination", "")

        if not source_str or not dest_str:
            return ToolResult(output="", success=False, error="source and destination are required")

        src = _resolve_path(source_str, ctx.working_directory)
        dst = _resolve_path(dest_str, ctx.working_directory)

        if not src.exists():
            return ToolResult(output="", success=False, error=f"Source not found: {src}")

        try:
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.move(str(src), str(dst))
        except OSError as e:
            return ToolResult(output="", success=False, error=f"Failed to move: {e}")

        return ToolResult(
            output=f"Moved {src} → {dst}",
            success=True,
            metadata={"source": str(src), "destination": str(dst)},
        )


class CopyFileTool(Tool):
    """Copy a file."""

    name = "copy_file"
    description = "Copy a file from source to destination."
    parameters = {
        "type": "object",
        "properties": {
            "source": {
                "type": "string",
                "description": "Source file path.",
            },
            "destination": {
                "type": "string",
                "description": "Destination file path.",
            },
        },
        "required": ["source", "destination"],
    }
    category = CATEGORY_FILESYSTEM
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        source_str = args.get("source", "")
        dest_str = args.get("destination", "")

        if not source_str or not dest_str:
            return ToolResult(output="", success=False, error="source and destination are required")

        src = _resolve_path(source_str, ctx.working_directory)
        dst = _resolve_path(dest_str, ctx.working_directory)

        if not src.exists():
            return ToolResult(output="", success=False, error=f"Source not found: {src}")
        if not src.is_file():
            return ToolResult(output="", success=False, error=f"Source is not a file: {src}")

        try:
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(str(src), str(dst))
        except OSError as e:
            return ToolResult(output="", success=False, error=f"Failed to copy: {e}")

        size = dst.stat().st_size
        return ToolResult(
            output=f"Copied {src} → {dst} ({size:,} bytes)",
            success=True,
            metadata={"source": str(src), "destination": str(dst), "size": size},
        )
