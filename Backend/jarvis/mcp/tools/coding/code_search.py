"""Code search tool — search code with symbol-aware patterns."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_CODING
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.coding.code_search")

_FILE_TYPE_FLAGS = {
    "python": "--include=*.py",
    "py": "--include=*.py",
    "javascript": "--include=*.js --include=*.jsx",
    "js": "--include=*.js --include=*.jsx",
    "typescript": "--include=*.ts --include=*.tsx",
    "ts": "--include=*.ts --include=*.tsx",
    "rust": "--include=*.rs",
    "go": "--include=*.go",
    "java": "--include=*.java",
    "c": "--include=*.c --include=*.h",
    "cpp": "--include=*.cpp --include=*.hpp --include=*.h",
    "ruby": "--include=*.rb",
    "swift": "--include=*.swift",
}


class CodeSearchTool(Tool):
    name = "code_search"
    description = (
        "Search code with symbol-aware grep patterns. "
        "Finds function definitions, class names, imports, and arbitrary patterns."
    )
    parameters = {
        "type": "object",
        "properties": {
            "query": {
                "type": "string",
                "description": "Search pattern (regex supported).",
            },
            "path": {
                "type": "string",
                "description": "Directory to search (default: working directory).",
            },
            "file_type": {
                "type": "string",
                "description": "Filter by language: python, javascript, typescript, rust, go, java, etc.",
            },
        },
        "required": ["query"],
    }
    category = CATEGORY_CODING
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        query = args["query"]
        search_path = args.get("path", "") or ctx.working_directory or "."
        file_type = args.get("file_type", "")
        try:
            cmd_parts = [
                "grep", "-rn", "--color=never",
                "--exclude-dir=.git",
                "--exclude-dir=node_modules",
                "--exclude-dir=__pycache__",
                "--exclude-dir=.venv",
                "--exclude-dir=target",
                "--exclude-dir=dist",
            ]
            if file_type and file_type.lower() in _FILE_TYPE_FLAGS:
                for flag in _FILE_TYPE_FLAGS[file_type.lower()].split():
                    cmd_parts.append(flag)

            cmd_parts.extend([query, search_path])
            proc = await asyncio.create_subprocess_shell(
                " ".join(cmd_parts),
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            stdout, stderr = await proc.communicate()
            output = stdout.decode().strip()

            if not output:
                return ToolResult(output=f"No matches found for '{query}'.")

            # Limit output to avoid token overflow
            lines = output.splitlines()
            if len(lines) > 100:
                output = "\n".join(lines[:100])
                output += f"\n\n... and {len(lines) - 100} more matches"

            return ToolResult(
                output=output,
                metadata={"match_count": len(lines)},
            )
        except Exception as e:
            logger.exception("Code search error")
            return ToolResult(output="", success=False, error=str(e))
