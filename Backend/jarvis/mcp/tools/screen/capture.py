"""Screen capture tool using macOS screencapture CLI."""

from __future__ import annotations

import asyncio
import base64
import logging
import tempfile
from pathlib import Path
from typing import Any

from jarvis.config.constants import CATEGORY_SCREEN
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.screen.capture")


class ScreenCaptureTool(Tool):
    name = "screen_capture"
    description = "Take a screenshot using macOS screencapture. Returns base64 image or file path."
    parameters = {
        "type": "object",
        "properties": {
            "type": {
                "type": "string",
                "enum": ["full", "window", "region"],
                "description": "Capture type: full screen, front window, or region.",
            },
            "path": {
                "type": "string",
                "description": "Output file path (optional, uses temp file if omitted).",
            },
        },
    }
    category = CATEGORY_SCREEN
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        capture_type = args.get("type", "full")
        output_path = args.get("path", "")
        try:
            if not output_path:
                tmp = tempfile.NamedTemporaryFile(suffix=".png", delete=False)
                output_path = tmp.name
                tmp.close()

            cmd = ["screencapture"]
            if capture_type == "window":
                cmd.append("-l")
                # Capture the front window
                cmd = ["screencapture", "-w", output_path]
            elif capture_type == "region":
                cmd = ["screencapture", "-s", output_path]
            else:
                cmd = ["screencapture", "-x", output_path]

            proc = await asyncio.create_subprocess_exec(
                *cmd,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            _, stderr = await proc.communicate()
            if proc.returncode != 0:
                return ToolResult(
                    output="", success=False,
                    error=f"screencapture failed: {stderr.decode().strip()}",
                )

            path_obj = Path(output_path)
            if not path_obj.exists():
                return ToolResult(output="", success=False, error="Screenshot file not created.")

            # Return base64 for temp files, path for explicit paths
            if args.get("path"):
                return ToolResult(
                    output=f"Screenshot saved to {output_path}",
                    metadata={"path": output_path},
                )

            img_data = path_obj.read_bytes()
            b64 = base64.b64encode(img_data).decode()
            return ToolResult(
                output=f"Screenshot captured ({len(img_data)} bytes)",
                metadata={"path": output_path},
                attachments=[{"type": "image", "format": "png", "data": b64}],
            )
        except Exception as e:
            logger.exception("Screen capture error")
            return ToolResult(output="", success=False, error=str(e))
