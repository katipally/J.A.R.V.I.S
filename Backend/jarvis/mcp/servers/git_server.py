"""Git MCP Server — Git operations for version control."""

import asyncio
from pathlib import Path
from mcp.server import Server
from mcp.server.stdio import stdio_server
import mcp.types as types

server = Server("jarvis-git")


@server.list_tools()
async def list_tools() -> list[types.Tool]:
    return [
        types.Tool(
            name="git_status",
            description="Get git status of the repository (short format).",
            inputSchema={
                "type": "object",
                "properties": {
                    "path": {"type": "string", "description": "Repository path (default: current dir)"},
                },
            },
        ),
        types.Tool(
            name="git_diff",
            description="Show git diff — unstaged changes, staged, or between commits.",
            inputSchema={
                "type": "object",
                "properties": {
                    "path": {"type": "string", "description": "Repository path"},
                    "staged": {"type": "boolean", "description": "Show staged changes"},
                    "ref": {"type": "string", "description": "Commit ref to diff against"},
                },
            },
        ),
        types.Tool(
            name="git_log",
            description="Show git commit log.",
            inputSchema={
                "type": "object",
                "properties": {
                    "path": {"type": "string", "description": "Repository path"},
                    "count": {"type": "integer", "description": "Number of commits (default 10)"},
                    "oneline": {"type": "boolean", "description": "One-line format"},
                },
            },
        ),
        types.Tool(
            name="git_commit",
            description="Create a git commit with the given message.",
            inputSchema={
                "type": "object",
                "properties": {
                    "path": {"type": "string", "description": "Repository path"},
                    "message": {"type": "string", "description": "Commit message"},
                    "add_all": {"type": "boolean", "description": "Stage all changes first"},
                },
                "required": ["message"],
            },
        ),
        types.Tool(
            name="git_branch",
            description="List, create, or switch branches.",
            inputSchema={
                "type": "object",
                "properties": {
                    "path": {"type": "string", "description": "Repository path"},
                    "action": {
                        "type": "string",
                        "enum": ["list", "create", "delete"],
                        "description": "Branch action (default: list)",
                    },
                    "name": {"type": "string", "description": "Branch name (for create/delete)"},
                },
            },
        ),
        types.Tool(
            name="git_checkout",
            description="Checkout a branch, tag, or commit.",
            inputSchema={
                "type": "object",
                "properties": {
                    "path": {"type": "string", "description": "Repository path"},
                    "ref": {"type": "string", "description": "Branch, tag, or commit to checkout"},
                    "create": {"type": "boolean", "description": "Create new branch (-b)"},
                },
                "required": ["ref"],
            },
        ),
        types.Tool(
            name="project_analyze",
            description="Analyze a project directory — detect framework, language, structure.",
            inputSchema={
                "type": "object",
                "properties": {
                    "path": {"type": "string", "description": "Project directory path"},
                },
                "required": ["path"],
            },
        ),
    ]


@server.call_tool()
async def call_tool(name: str, arguments: dict) -> list[types.TextContent]:
    try:
        result = await _execute_tool(name, arguments)
        return [types.TextContent(type="text", text=result)]
    except Exception as e:
        return [types.TextContent(type="text", text=f"Error: {str(e)}")]


async def _execute_tool(name: str, args: dict) -> str:
    if name == "git_status":
        return await _git_cmd(args.get("path", "."), ["git", "status", "--short"])
    elif name == "git_diff":
        cmd = ["git", "diff"]
        if args.get("staged"):
            cmd.append("--staged")
        if args.get("ref"):
            cmd.append(args["ref"])
        return await _git_cmd(args.get("path", "."), cmd)
    elif name == "git_log":
        count = args.get("count", 10)
        cmd = ["git", "log", f"-{count}"]
        if args.get("oneline"):
            cmd.append("--oneline")
        return await _git_cmd(args.get("path", "."), cmd)
    elif name == "git_commit":
        path = args.get("path", ".")
        if args.get("add_all"):
            await _git_cmd(path, ["git", "add", "-A"])
        return await _git_cmd(path, ["git", "commit", "-m", args["message"]])
    elif name == "git_branch":
        path = args.get("path", ".")
        action = args.get("action", "list")
        if action == "list":
            return await _git_cmd(path, ["git", "branch", "-a"])
        elif action == "create":
            if not args.get("name"):
                return "Error: branch name required for create"
            return await _git_cmd(path, ["git", "branch", args["name"]])
        elif action == "delete":
            if not args.get("name"):
                return "Error: branch name required for delete"
            return await _git_cmd(path, ["git", "branch", "-d", args["name"]])
        return f"Unknown action: {action}"
    elif name == "git_checkout":
        path = args.get("path", ".")
        cmd = ["git", "checkout"]
        if args.get("create"):
            cmd.append("-b")
        cmd.append(args["ref"])
        return await _git_cmd(path, cmd)
    elif name == "project_analyze":
        return await _project_analyze(args)
    else:
        return f"Unknown tool: {name}"


async def _git_cmd(path: str, cmd: list[str]) -> str:
    try:
        proc = await asyncio.create_subprocess_exec(
            *cmd,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
            cwd=path,
        )
        stdout, stderr = await asyncio.wait_for(proc.communicate(), timeout=30)
        output = stdout.decode("utf-8", errors="replace")
        err = stderr.decode("utf-8", errors="replace")
        if proc.returncode != 0:
            return f"{output}\n{err}".strip()
        return output or "OK"
    except Exception as e:
        return f"Git error: {e}"


async def _project_analyze(args: dict) -> str:
    path = Path(args["path"])
    if not path.exists():
        return f"Directory not found: {path}"

    info = {"path": str(path), "languages": [], "frameworks": []}

    indicators = {
        "package.json": ("JavaScript/TypeScript", "Node.js"),
        "pyproject.toml": ("Python", None),
        "Cargo.toml": ("Rust", "Cargo"),
        "go.mod": ("Go", None),
        "Package.swift": ("Swift", "Swift Package Manager"),
        "pom.xml": ("Java", "Maven"),
        "build.gradle": ("Java/Kotlin", "Gradle"),
        "Gemfile": ("Ruby", "Bundler"),
        "Makefile": (None, "Make"),
        ".gitignore": (None, "Git"),
    }

    for filename, (lang, fw) in indicators.items():
        if (path / filename).exists():
            if lang and lang not in info["languages"]:
                info["languages"].append(lang)
            if fw and fw not in info["frameworks"]:
                info["frameworks"].append(fw)

    ext_counts = {}
    for f in path.rglob("*"):
        if f.is_file() and not any(p.startswith(".") for p in f.parts):
            ext = f.suffix.lower()
            if ext:
                ext_counts[ext] = ext_counts.get(ext, 0) + 1

    top_exts = sorted(ext_counts.items(), key=lambda x: -x[1])[:10]
    info["file_types"] = {ext: count for ext, count in top_exts}

    lines = [f"Project: {path.name}", f"Languages: {', '.join(info['languages']) or 'Unknown'}"]
    if info["frameworks"]:
        lines.append(f"Frameworks: {', '.join(info['frameworks'])}")
    lines.append("File types:")
    for ext, count in top_exts:
        lines.append(f"  {ext}: {count} files")

    return "\n".join(lines)


async def main():
    async with stdio_server() as (read_stream, write_stream):
        await server.run(read_stream, write_stream, server.create_initialization_options())


if __name__ == "__main__":
    asyncio.run(main())
