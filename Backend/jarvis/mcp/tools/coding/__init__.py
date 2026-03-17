"""Coding tools — git, project analysis, code search."""

from jarvis.tools.base import ToolRegistry


def register_coding_tools(registry: ToolRegistry) -> None:
    from jarvis.tools.coding.code_search import CodeSearchTool
    from jarvis.tools.coding.git import (
        GitBranchTool,
        GitCommitTool,
        GitDiffTool,
        GitLogTool,
        GitPullTool,
        GitPushTool,
        GitStatusTool,
    )
    from jarvis.tools.coding.project import ProjectAnalyzeTool

    registry.register(GitStatusTool())
    registry.register(GitCommitTool())
    registry.register(GitDiffTool())
    registry.register(GitLogTool())
    registry.register(GitBranchTool())
    registry.register(GitPushTool())
    registry.register(GitPullTool())
    registry.register(ProjectAnalyzeTool())
    registry.register(CodeSearchTool())