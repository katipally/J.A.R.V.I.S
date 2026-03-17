"""Screen OCR tool — extract text from screenshot using macOS Vision framework."""

from __future__ import annotations

import asyncio
import logging
import tempfile
from pathlib import Path
from typing import Any

from jarvis.config.constants import CATEGORY_SCREEN
from jarvis.tools.base import PermissionLevel, Tool, ToolContext, ToolResult

logger = logging.getLogger("jarvis.tools.screen.ocr")

# Inline Swift helper that uses Vision framework for OCR
_SWIFT_OCR_SCRIPT = r"""
import Cocoa
import Vision

let args = CommandLine.arguments
guard args.count > 1 else { print("Usage: ocr <image_path>"); exit(1) }
let path = args[1]
guard let image = NSImage(contentsOfFile: path),
      let tiffData = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiffData),
      let cgImage = bitmap.cgImage else {
    print("Error: Cannot load image")
    exit(1)
}
let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
let handler = VNImageRequestHandler(cgImage: cgImage)
try handler.perform([request])
guard let observations = request.results else { exit(0) }
for obs in observations {
    if let candidate = obs.topCandidates(1).first {
        print(candidate.string)
    }
}
"""


class ScreenOCRTool(Tool):
    name = "screen_ocr"
    description = (
        "Extract text from a screenshot using macOS Vision framework OCR. "
        "Takes a screenshot if no image_path provided."
    )
    parameters = {
        "type": "object",
        "properties": {
            "image_path": {
                "type": "string",
                "description": "Path to image file (optional, takes screenshot if omitted).",
            },
        },
    }
    category = CATEGORY_SCREEN
    permission = PermissionLevel.SAFE

    async def execute(self, args: dict[str, Any], ctx: ToolContext) -> ToolResult:
        image_path = args.get("image_path", "")
        try:
            if not image_path:
                tmp = tempfile.NamedTemporaryFile(suffix=".png", delete=False)
                image_path = tmp.name
                tmp.close()
                proc = await asyncio.create_subprocess_exec(
                    "screencapture", "-x", image_path,
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE,
                )
                await proc.communicate()
                if proc.returncode != 0:
                    return ToolResult(output="", success=False, error="Failed to capture screen.")

            if not Path(image_path).exists():
                return ToolResult(output="", success=False, error=f"Image not found: {image_path}")

            text = await self._ocr_with_vision(image_path)
            if text is None:
                text = await self._ocr_fallback(image_path)

            return ToolResult(
                output=text or "No text detected.",
                metadata={"image_path": image_path},
            )
        except Exception as e:
            logger.exception("Screen OCR error")
            return ToolResult(output="", success=False, error=str(e))

    async def _ocr_with_vision(self, image_path: str) -> str | None:
        """Use macOS Vision framework via swift CLI helper."""
        try:
            swift_file = tempfile.NamedTemporaryFile(
                suffix=".swift", delete=False, mode="w",
            )
            swift_file.write(_SWIFT_OCR_SCRIPT)
            swift_file.close()
            proc = await asyncio.create_subprocess_exec(
                "swift", swift_file.name, image_path,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            stdout, stderr = await proc.communicate()
            Path(swift_file.name).unlink(missing_ok=True)
            if proc.returncode != 0:
                logger.warning("Vision OCR failed: %s", stderr.decode().strip())
                return None
            return stdout.decode().strip()
        except Exception:
            logger.warning("Vision OCR unavailable, using fallback")
            return None

    async def _ocr_fallback(self, image_path: str) -> str:
        """Rough fallback using sips metadata (limited)."""
        proc = await asyncio.create_subprocess_exec(
            "sips", "--getProperty", "all", image_path,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        stdout, _ = await proc.communicate()
        return f"[OCR fallback — image info]\n{stdout.decode().strip()}"
