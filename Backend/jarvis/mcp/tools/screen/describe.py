"""Screen describe tool — capture and send to vision model for description."""

from __future__ import annotations

import asyncio
import base64
import logging
import tempfile
from pathlib import Path
from typing import Any

from jarvis.config.constants import CATEGORY_SCREEN
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.screen.describe")


class ScreenDescribeTool(Tool):
    name = "screen_describe"
    description = (
        "Capture the screen and send it to a vision model for a description of what is shown."
    )
    parameters = {
        "type": "object",
        "properties": {
            "question": {
                "type": "string",
                "description": "Optional question or prompt about the screen content.",
            },
        },
    }
    category = CATEGORY_SCREEN
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        question = args.get("question", "Describe what is on the screen.")
        try:
            tmp = tempfile.NamedTemporaryFile(suffix=".png", delete=False)
            screenshot_path = tmp.name
            tmp.close()

            proc = await asyncio.create_subprocess_exec(
                "screencapture", "-x", screenshot_path,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            await proc.communicate()
            if proc.returncode != 0:
                return ToolResult(output="", success=False, error="Failed to capture screen.")

            path_obj = Path(screenshot_path)
            if not path_obj.exists():
                return ToolResult(output="", success=False, error="Screenshot file not created.")

            img_data = path_obj.read_bytes()
            b64 = base64.b64encode(img_data).decode()

            # Use ollama vision model
            try:
                from jarvis.core.ollama_client import ollama_client

                response = await ollama_client.chat(
                    model="llava",
                    messages=[
                        {
                            "role": "user",
                            "content": question,
                            "images": [b64],
                        }
                    ],
                )
                description = response.get("message", {}).get("content", "No description returned.")
            except ImportError:
                logger.warning("ollama_client not available, returning raw image info")
                description = (
                    f"Screenshot captured ({len(img_data)} bytes). "
                    "Vision model not available for description."
                )

            return ToolResult(
                output=description,
                metadata={"screenshot_path": screenshot_path},
                attachments=[{"type": "image", "format": "png", "data": b64}],
            )
        except Exception as e:
            logger.exception("Screen describe error")
            return ToolResult(output="", success=False, error=str(e))
