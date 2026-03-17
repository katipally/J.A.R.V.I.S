"""Project analysis tool — detect project type and structure."""

from __future__ import annotations

import asyncio
import logging
from pathlib import Path
from typing import Any

from jarvis.config.constants import CATEGORY_CODING
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.coding.project")

# Marker files → project type + framework
_PROJECT_MARKERS = {
    "package.json": ("node", None),
    "pyproject.toml": ("python", None),
    "setup.py": ("python", None),
    "requirements.txt": ("python", None),
    "Cargo.toml": ("rust", None),
    "go.mod": ("go", None),
    "pom.xml": ("java", "maven"),
    "build.gradle": ("java", "gradle"),
    "Gemfile": ("ruby", None),
    "composer.json": ("php", None),
    "Makefile": (None, "make"),
    "CMakeLists.txt": ("c/cpp", "cmake"),
    "Dockerfile": (None, "docker"),
}


class ProjectAnalyzeTool(Tool):
    name = "project_analyze"
    description = (
        "Analyze a project directory: detect language, framework, "
        "dependencies, and show file tree."
    )
    parameters = {
        "type": "object",
        "properties": {
            "path": {
                "type": "string",
                "description": "Project directory path (default: working directory).",
            },
        },
    }
    category = CATEGORY_CODING
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        project_dir = args.get("path", "") or ctx.working_directory or "."
        path = Path(project_dir).resolve()
        if not path.is_dir():
            return ToolResult(output="", success=False, error=f"Not a directory: {path}")
        try:
            # Detect project type
            detected_lang = None
            detected_framework = None
            found_markers = []
            for marker, (lang, fw) in _PROJECT_MARKERS.items():
                if (path / marker).exists():
                    found_markers.append(marker)
                    if lang and not detected_lang:
                        detected_lang = lang
                    if fw:
                        detected_framework = fw

            # Try to detect framework from package.json
            pkg_json = path / "package.json"
            if pkg_json.exists():
                try:
                    import json
                    data = json.loads(pkg_json.read_text())
                    deps = {**data.get("dependencies", {}), **data.get("devDependencies", {})}
                    if "next" in deps:
                        detected_framework = "Next.js"
                    elif "react" in deps:
                        detected_framework = "React"
                    elif "vue" in deps:
                        detected_framework = "Vue"
                    elif "express" in deps:
                        detected_framework = "Express"
                except Exception as exc:
                    logger.debug("Failed to parse package.json: %s", exc)

            # Build file tree (max depth 2, skip hidden/node_modules)
            tree = await self._build_tree(path, max_depth=2)

            lines = [f"Project: {path.name}", f"Path: {path}"]
            if detected_lang:
                lines.append(f"Language: {detected_lang}")
            if detected_framework:
                lines.append(f"Framework: {detected_framework}")
            if found_markers:
                lines.append(f"Config files: {', '.join(found_markers)}")
            lines.append("")
            lines.append("File tree:")
            lines.append(tree)

            return ToolResult(output="\n".join(lines))
        except Exception as e:
            logger.exception("Project analyze error")
            return ToolResult(output="", success=False, error=str(e))

    async def _build_tree(self, root: Path, max_depth: int) -> str:
        """Build a simple file tree string."""
        skip = {".git", "node_modules", "__pycache__", ".venv", "venv", ".tox", "target", "dist", "build"}
        lines: list[str] = []

        def _walk(p: Path, prefix: str, depth: int) -> None:
            if depth > max_depth:
                return
            try:
                entries = sorted(p.iterdir(), key=lambda e: (not e.is_dir(), e.name.lower()))
            except PermissionError:
                return
            dirs = [e for e in entries if e.is_dir() and e.name not in skip and not e.name.startswith(".")]
            files = [e for e in entries if e.is_file() and not e.name.startswith(".")]
            items = dirs + files
            for i, entry in enumerate(items):
                connector = "└── " if i == len(items) - 1 else "├── "
                lines.append(f"{prefix}{connector}{entry.name}{'/' if entry.is_dir() else ''}")
                if entry.is_dir():
                    extension = "    " if i == len(items) - 1 else "│   "
                    _walk(entry, prefix + extension, depth + 1)

        _walk(root, "", 0)
        return "\n".join(lines[:200])  # Cap output
