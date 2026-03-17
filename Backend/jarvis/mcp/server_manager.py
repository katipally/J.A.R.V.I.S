"""MCP Server Manager — Launches and manages stdio MCP tool servers."""

import asyncio
import logging
import json
from typing import Optional
from contextlib import AsyncExitStack
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

logger = logging.getLogger("jarvis.mcp")


class MCPServerInstance:
    """A running MCP server connection."""

    def __init__(self, name: str, session: ClientSession, tools: list[dict]):
        self.name = name
        self.session = session
        self.tools = tools

    async def call_tool(self, tool_name: str, arguments: dict) -> str:
        """Call a tool on this MCP server."""
        result = await self.session.call_tool(tool_name, arguments)
        # Extract text content from result
        if result.content:
            texts = []
            for block in result.content:
                if hasattr(block, "text"):
                    texts.append(block.text)
            return "\n".join(texts) if texts else str(result.content)
        return ""


class MCPServerManager:
    """Manages all MCP stdio server connections."""

    def __init__(self):
        self._servers: dict[str, MCPServerInstance] = {}
        self._exit_stack = AsyncExitStack()
        self._configs: list[dict] = []

    def register_server(self, name: str, command: str, args: list[str] = None, env: dict = None):
        """Register an MCP server configuration for later launch."""
        self._configs.append({
            "name": name,
            "command": command,
            "args": args or [],
            "env": env or {},
        })

    async def start_all(self):
        """Launch all registered MCP servers."""
        for config in self._configs:
            try:
                await self._start_server(config)
                logger.info(f"MCP server '{config['name']}' started with {len(self._servers[config['name']].tools)} tools")
            except Exception as e:
                logger.error(f"Failed to start MCP server '{config['name']}': {e}")

    async def _start_server(self, config: dict):
        """Start a single MCP server."""
        server_params = StdioServerParameters(
            command=config["command"],
            args=config["args"],
            env=config.get("env"),
        )

        # Use the exit stack to manage the server lifecycle
        stdio_transport = await self._exit_stack.enter_async_context(
            stdio_client(server_params)
        )
        read_stream, write_stream = stdio_transport
        session = await self._exit_stack.enter_async_context(
            ClientSession(read_stream, write_stream)
        )

        await session.initialize()

        # List available tools
        tools_result = await session.list_tools()
        tools = [
            {
                "name": tool.name,
                "description": tool.description or "",
                "input_schema": tool.inputSchema if hasattr(tool, "inputSchema") else {},
            }
            for tool in tools_result.tools
        ]

        self._servers[config["name"]] = MCPServerInstance(
            name=config["name"],
            session=session,
            tools=tools,
        )

    async def stop_all(self):
        """Stop all MCP servers."""
        await self._exit_stack.aclose()
        self._servers.clear()
        logger.info("All MCP servers stopped")

    def get_server(self, name: str) -> Optional[MCPServerInstance]:
        """Get a running MCP server by name."""
        return self._servers.get(name)

    def get_all_tools(self) -> list[dict]:
        """Get all tools from all MCP servers with server prefix."""
        all_tools = []
        for server_name, server in self._servers.items():
            for tool in server.tools:
                all_tools.append({
                    **tool,
                    "server": server_name,
                    "full_name": f"{server_name}__{tool['name']}",
                })
        return all_tools

    def get_tools_for_server(self, server_name: str) -> list[dict]:
        """Get all tools for a specific server."""
        server = self._servers.get(server_name)
        if not server:
            return []
        return server.tools

    async def call_tool(self, server_name: str, tool_name: str, arguments: dict) -> str:
        """Call a tool on a specific MCP server."""
        server = self._servers.get(server_name)
        if not server:
            raise ValueError(f"MCP server '{server_name}' not found")
        return await server.call_tool(tool_name, arguments)

    @property
    def server_names(self) -> list[str]:
        return list(self._servers.keys())

    @property
    def is_ready(self) -> bool:
        return len(self._servers) > 0


# Global MCP manager instance
mcp_manager = MCPServerManager()

# Register MCP servers — only custom tools not covered by DeepAgents built-ins
import sys

python_path = sys.executable

mcp_manager.register_server(
    name="macos",
    command=python_path,
    args=["-m", "jarvis.mcp.servers.macos_server"],
)
mcp_manager.register_server(
    name="screen",
    command=python_path,
    args=["-m", "jarvis.mcp.servers.screen_server"],
)
mcp_manager.register_server(
    name="git",
    command=python_path,
    args=["-m", "jarvis.mcp.servers.git_server"],
)
