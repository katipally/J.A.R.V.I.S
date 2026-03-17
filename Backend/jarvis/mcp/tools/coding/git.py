"""Git tools — status, commit, diff, log, branch, push, pull."""

from __future__ import annotations

import asyncio
import logging
from typing import Any

from jarvis.config.constants import CATEGORY_CODING
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.coding.git")


async def _run_git(args: list[str], cwd: str | None = None) -> tuple[int, str, str]:
    proc = await asyncio.create_subprocess_exec(
        "git", *args,
        cwd=cwd,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()
    return proc.returncode, stdout.decode().strip(), stderr.decode().strip()


class GitStatusTool(Tool):
    name = "git_status"
    description = "Show the working tree status (git status)."
    parameters = {
        "type": "object",
        "properties": {
            "path": {"type": "string", "description": "Repository path (default: working directory)."},
        },
    }
    category = CATEGORY_CODING
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        cwd = args.get("path") or ctx.working_directory
        try:
            rc, out, err = await _run_git(["status", "--short"], cwd)
            if rc != 0:
                return ToolResult(output="", success=False, error=err)
            return ToolResult(output=out or "Working tree clean.")
        except Exception as e:
            return ToolResult(output="", success=False, error=str(e))


class GitCommitTool(Tool):
    name = "git_commit"
    description = "Stage files and create a git commit."
    parameters = {
        "type": "object",
        "properties": {
            "message": {"type": "string", "description": "Commit message."},
            "files": {
                "type": "array",
                "items": {"type": "string"},
                "description": "Files to stage (default: all changed files).",
            },
            "path": {"type": "string", "description": "Repository path."},
        },
        "required": ["message"],
    }
    category = CATEGORY_CODING
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        cwd = args.get("path") or ctx.working_directory
        files = args.get("files", [])
        message = args["message"]
        try:
            add_args = files if files else ["-A"]
            rc, _, err = await _run_git(["add", *add_args], cwd)
            if rc != 0:
                return ToolResult(output="", success=False, error=f"git add failed: {err}")
            rc, out, err = await _run_git(["commit", "-m", message], cwd)
            if rc != 0:
                return ToolResult(output="", success=False, error=f"git commit failed: {err}")
            return ToolResult(output=out)
        except Exception as e:
            return ToolResult(output="", success=False, error=str(e))


class GitDiffTool(Tool):
    name = "git_diff"
    description = "Show changes in the working directory or between commits."
    parameters = {
        "type": "object",
        "properties": {
            "ref": {"type": "string", "description": "Ref to diff against (e.g. HEAD, branch name)."},
            "staged": {"type": "boolean", "description": "Show staged changes (default: false)."},
            "file": {"type": "string", "description": "Limit diff to a specific file."},
            "path": {"type": "string", "description": "Repository path."},
        },
    }
    category = CATEGORY_CODING
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        cwd = args.get("path") or ctx.working_directory
        cmd = ["diff"]
        if args.get("staged"):
            cmd.append("--cached")
        if args.get("ref"):
            cmd.append(args["ref"])
        if args.get("file"):
            cmd.extend(["--", args["file"]])
        try:
            rc, out, err = await _run_git(cmd, cwd)
            if rc != 0:
                return ToolResult(output="", success=False, error=err)
            return ToolResult(output=out or "No changes.")
        except Exception as e:
            return ToolResult(output="", success=False, error=str(e))


class GitLogTool(Tool):
    name = "git_log"
    description = "Show recent commit history."
    parameters = {
        "type": "object",
        "properties": {
            "count": {"type": "integer", "description": "Number of commits (default 10)."},
            "oneline": {"type": "boolean", "description": "One-line format (default true)."},
            "path": {"type": "string", "description": "Repository path."},
        },
    }
    category = CATEGORY_CODING
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        cwd = args.get("path") or ctx.working_directory
        count = args.get("count", 10)
        cmd = ["log", f"-{count}"]
        if args.get("oneline", True):
            cmd.append("--oneline")
        try:
            rc, out, err = await _run_git(cmd, cwd)
            if rc != 0:
                return ToolResult(output="", success=False, error=err)
            return ToolResult(output=out or "No commits.")
        except Exception as e:
            return ToolResult(output="", success=False, error=str(e))


class GitBranchTool(Tool):
    name = "git_branch"
    description = "List, create, or switch git branches."
    parameters = {
        "type": "object",
        "properties": {
            "action": {
                "type": "string",
                "enum": ["list", "create", "switch", "delete"],
                "description": "Branch action.",
            },
            "name": {"type": "string", "description": "Branch name (for create/switch/delete)."},
            "path": {"type": "string", "description": "Repository path."},
        },
    }
    category = CATEGORY_CODING
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        cwd = args.get("path") or ctx.working_directory
        action = args.get("action", "list")
        name = args.get("name", "")
        try:
            if action == "list":
                rc, out, err = await _run_git(["branch", "-a"], cwd)
            elif action == "create":
                if not name:
                    return ToolResult(output="", success=False, error="Branch name required.")
                rc, out, err = await _run_git(["checkout", "-b", name], cwd)
            elif action == "switch":
                if not name:
                    return ToolResult(output="", success=False, error="Branch name required.")
                rc, out, err = await _run_git(["checkout", name], cwd)
            elif action == "delete":
                if not name:
                    return ToolResult(output="", success=False, error="Branch name required.")
                rc, out, err = await _run_git(["branch", "-d", name], cwd)
            else:
                return ToolResult(output=f"Unknown action: {action}", success=False)
            if rc != 0:
                return ToolResult(output="", success=False, error=err)
            return ToolResult(output=out or f"Branch {action} completed.")
        except Exception as e:
            return ToolResult(output="", success=False, error=str(e))


class GitPushTool(Tool):
    name = "git_push"
    description = "Push commits to a remote repository."
    parameters = {
        "type": "object",
        "properties": {
            "remote": {"type": "string", "description": "Remote name (default: origin)."},
            "branch": {"type": "string", "description": "Branch name."},
            "path": {"type": "string", "description": "Repository path."},
        },
    }
    category = CATEGORY_CODING
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        cwd = args.get("path") or ctx.working_directory
        remote = args.get("remote", "origin")
        cmd = ["push", remote]
        if args.get("branch"):
            cmd.append(args["branch"])
        try:
            rc, out, err = await _run_git(cmd, cwd)
            if rc != 0:
                return ToolResult(output="", success=False, error=err)
            return ToolResult(output=out or err or "Push completed.")
        except Exception as e:
            return ToolResult(output="", success=False, error=str(e))


class GitPullTool(Tool):
    name = "git_pull"
    description = "Pull latest changes from a remote repository."
    parameters = {
        "type": "object",
        "properties": {
            "remote": {"type": "string", "description": "Remote name (default: origin)."},
            "branch": {"type": "string", "description": "Branch name."},
            "path": {"type": "string", "description": "Repository path."},
        },
    }
    category = CATEGORY_CODING
    permission = PermissionLevel.MODERATE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        cwd = args.get("path") or ctx.working_directory
        remote = args.get("remote", "origin")
        cmd = ["pull", remote]
        if args.get("branch"):
            cmd.append(args["branch"])
        try:
            rc, out, err = await _run_git(cmd, cwd)
            if rc != 0:
                return ToolResult(output="", success=False, error=err)
            return ToolResult(output=out or "Pull completed.")
        except Exception as e:
            return ToolResult(output="", success=False, error=str(e))
