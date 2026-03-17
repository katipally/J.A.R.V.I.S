"""Search tools — glob, grep, and file info."""

from __future__ import annotations

import glob as glob_module
import logging
import os
import re
import stat
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from jarvis.config.constants import CATEGORY_FILESYSTEM
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.filesystem.search")

MAX_GLOB_RESULTS = 1000
MAX_GREP_RESULTS = 200


class GlobFilesTool(Tool):
    """Find files matching a glob pattern."""

    name = "glob_files"
    description = (
        "Find files matching a glob pattern (e.g. '**/*.py', 'src/**/*.ts'). "
        "Returns matching file paths."
    )
    parameters = {
        "type": "object",
        "properties": {
            "pattern": {
                "type": "string",
                "description": "Glob pattern to match (e.g. '**/*.py').",
            },
            "path": {
                "type": "string",
                "description": "Directory to search in. Defaults to working directory.",
            },
        },
        "required": ["pattern"],
    }
    category = CATEGORY_FILESYSTEM
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        pattern = args.get("pattern", "")
        base_path = args.get("path", "")

        if not pattern:
            return ToolResult(output="", success=False, error="pattern is required")

        search_dir = Path(base_path).expanduser() if base_path else None
        if search_dir and not search_dir.is_absolute() and ctx.working_directory:
            search_dir = Path(ctx.working_directory) / search_dir
        elif not search_dir and ctx.working_directory:
            search_dir = Path(ctx.working_directory)
        elif not search_dir:
            search_dir = Path.cwd()

        full_pattern = str(search_dir / pattern)
        try:
            matches = sorted(glob_module.glob(full_pattern, recursive=True))
        except Exception as e:
            return ToolResult(output="", success=False, error=f"Glob error: {e}")

        total = len(matches)
        truncated = total > MAX_GLOB_RESULTS
        if truncated:
            matches = matches[:MAX_GLOB_RESULTS]

        if not matches:
            return ToolResult(
                output=f"No files matched pattern: {pattern}",
                success=True,
                metadata={"count": 0},
            )

        output = "\n".join(matches)
        if truncated:
            output += f"\n... ({total} total, showing first {MAX_GLOB_RESULTS})"

        return ToolResult(
            output=output,
            success=True,
            metadata={"count": total, "truncated": truncated},
        )


class GrepContentTool(Tool):
    """Search file contents using regex."""

    name = "grep_content"
    description = (
        "Search file contents for a regex pattern. "
        "Returns matching lines with file paths and line numbers."
    )
    parameters = {
        "type": "object",
        "properties": {
            "pattern": {
                "type": "string",
                "description": "Regex pattern to search for.",
            },
            "path": {
                "type": "string",
                "description": "File or directory to search. Defaults to working directory.",
            },
            "include": {
                "type": "string",
                "description": "Glob pattern to filter files (e.g. '*.py').",
            },
            "ignore_case": {
                "type": "boolean",
                "description": "Case-insensitive search. Default: false.",
            },
        },
        "required": ["pattern"],
    }
    category = CATEGORY_FILESYSTEM
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        pattern_str = args.get("pattern", "")
        base_path = args.get("path", "")
        include = args.get("include", "")
        ignore_case = args.get("ignore_case", False)

        if not pattern_str:
            return ToolResult(output="", success=False, error="pattern is required")

        flags = re.IGNORECASE if ignore_case else 0
        try:
            regex = re.compile(pattern_str, flags)
        except re.error as e:
            return ToolResult(output="", success=False, error=f"Invalid regex: {e}")

        search_dir = Path(base_path).expanduser() if base_path else None
        if search_dir and not search_dir.is_absolute() and ctx.working_directory:
            search_dir = Path(ctx.working_directory) / search_dir
        elif not search_dir and ctx.working_directory:
            search_dir = Path(ctx.working_directory)
        elif not search_dir:
            search_dir = Path.cwd()

        results: list[str] = []
        files_searched = 0

        # Determine files to search
        if search_dir.is_file():
            files = [search_dir]
        else:
            file_pattern = include or "*"
            files = sorted(search_dir.rglob(file_pattern))

        for fp in files:
            if not fp.is_file():
                continue
            files_searched += 1
            try:
                text = fp.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                continue

            for line_num, line in enumerate(text.splitlines(), 1):
                if regex.search(line):
                    results.append(f"{fp}:{line_num}: {line.rstrip()}")
                    if len(results) >= MAX_GREP_RESULTS:
                        break
            if len(results) >= MAX_GREP_RESULTS:
                break

        if not results:
            return ToolResult(
                output=f"No matches for pattern: {pattern_str} ({files_searched} files searched)",
                success=True,
                metadata={"matches": 0, "files_searched": files_searched},
            )

        output = "\n".join(results)
        truncated = len(results) >= MAX_GREP_RESULTS
        if truncated:
            output += f"\n... (truncated at {MAX_GREP_RESULTS} matches)"

        return ToolResult(
            output=output,
            success=True,
            metadata={
                "matches": len(results),
                "files_searched": files_searched,
                "truncated": truncated,
            },
        )


class FileInfoTool(Tool):
    """Get file metadata (stat info)."""

    name = "file_info"
    description = "Get metadata about a file: size, permissions, modification time, type."
    parameters = {
        "type": "object",
        "properties": {
            "path": {
                "type": "string",
                "description": "Path to the file or directory.",
            },
        },
        "required": ["path"],
    }
    category = CATEGORY_FILESYSTEM
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        path_str = args.get("path", "")
        if not path_str:
            return ToolResult(output="", success=False, error="path is required")

        file_path = Path(path_str).expanduser()
        if not file_path.is_absolute() and ctx.working_directory:
            file_path = Path(ctx.working_directory) / file_path

        if not file_path.exists():
            return ToolResult(output="", success=False, error=f"Path not found: {file_path}")

        try:
            st = file_path.stat()
        except OSError as e:
            return ToolResult(output="", success=False, error=f"Cannot stat: {e}")

        file_type = "file" if file_path.is_file() else "directory" if file_path.is_dir() else "other"
        perms = stat.filemode(st.st_mode)
        mtime = datetime.fromtimestamp(st.st_mtime, tz=timezone.utc).isoformat()
        ctime = datetime.fromtimestamp(st.st_ctime, tz=timezone.utc).isoformat()

        info_lines = [
            f"Path: {file_path}",
            f"Type: {file_type}",
            f"Size: {st.st_size:,} bytes",
            f"Permissions: {perms}",
            f"Owner UID: {st.st_uid}",
            f"Group GID: {st.st_gid}",
            f"Modified: {mtime}",
            f"Created: {ctime}",
        ]

        return ToolResult(
            output="\n".join(info_lines),
            success=True,
            metadata={
                "path": str(file_path),
                "type": file_type,
                "size": st.st_size,
                "permissions": perms,
            },
        )
