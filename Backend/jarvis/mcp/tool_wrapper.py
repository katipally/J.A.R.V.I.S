"""MCP Tool Wrapper — Converts MCP tools to LangChain StructuredTools with proper schemas."""

import logging
from typing import Optional
from pydantic import create_model, Field
from langchain_core.tools import StructuredTool

from jarvis.mcp.server_manager import mcp_manager

logger = logging.getLogger("jarvis.mcp.tool_wrapper")

# JSON Schema type → Python type mapping
_TYPE_MAP = {
    "string": str,
    "integer": int,
    "number": float,
    "boolean": bool,
    "array": list,
    "object": dict,
}


def _schema_to_pydantic(tool_name: str, json_schema: dict):
    """Convert a JSON Schema to a Pydantic model for LangChain tool args."""
    fields = {}
    props = json_schema.get("properties", {})
    required = set(json_schema.get("required", []))

    for prop_name, prop_info in props.items():
        py_type = _TYPE_MAP.get(prop_info.get("type", "string"), str)
        desc = prop_info.get("description", "")
        if prop_name in required:
            fields[prop_name] = (py_type, Field(description=desc))
        else:
            fields[prop_name] = (Optional[py_type], Field(default=None, description=desc))

    if not fields:
        fields["dummy"] = (Optional[str], Field(default=None, description="unused"))

    safe_name = tool_name.replace(".", "_").replace("-", "_") + "_Args"
    return create_model(safe_name, **fields)


def create_mcp_langchain_tools(server_names: list[str]) -> list[StructuredTool]:
    """Create LangChain StructuredTools from MCP servers with proper schemas.

    Args:
        server_names: List of MCP server names to get tools from.

    Returns:
        List of LangChain StructuredTool instances.
    """
    tools = []

    for server_name in server_names:
        server = mcp_manager.get_server(server_name)
        if not server:
            logger.warning(f"MCP server '{server_name}' not available")
            continue

        for tool_def in server.tools:
            _sn = server_name
            _tn = tool_def["name"]
            _desc = tool_def.get("description", f"MCP tool: {_tn}")
            _schema = tool_def.get("input_schema", {"type": "object", "properties": {}})

            # Build proper Pydantic args schema
            try:
                args_model = _schema_to_pydantic(f"{_sn}__{_tn}", _schema)
            except Exception as e:
                logger.warning(f"Failed to build schema for {_sn}__{_tn}: {e}")
                args_model = None

            # Create async callable with proper closure
            async def _call_mcp(sn=_sn, tn=_tn, **kwargs) -> str:
                # Filter out None values (optional params not provided)
                clean_args = {k: v for k, v in kwargs.items() if v is not None and k != "dummy"}
                try:
                    return await mcp_manager.call_tool(sn, tn, clean_args)
                except Exception as e:
                    return f"Tool error: {e}"

            tools.append(StructuredTool.from_function(
                coroutine=_call_mcp,
                name=f"{_sn}__{_tn}",
                description=_desc,
                args_schema=args_model,
            ))

    return tools
