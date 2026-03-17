"""Screen MCP Server — Wraps screen capture, OCR, and vision tools."""

import asyncio
import os
import tempfile
from mcp.server import Server
from mcp.server.stdio import stdio_server
import mcp.types as types

server = Server("jarvis-screen")


@server.list_tools()
async def list_tools() -> list[types.Tool]:
    return [
        types.Tool(
            name="screen_capture",
            description="Capture a screenshot (full screen, window, or region).",
            inputSchema={
                "type": "object",
                "properties": {
                    "region": {"type": "string", "description": "'full', 'window', or 'x,y,w,h'"},
                    "output_path": {"type": "string", "description": "Output path (optional)"},
                },
            },
        ),
        types.Tool(
            name="screen_ocr",
            description="Read text from the screen using OCR.",
            inputSchema={
                "type": "object",
                "properties": {
                    "image_path": {"type": "string", "description": "Path to image (or captures current screen)"},
                    "region": {"type": "string", "description": "Screen region to OCR: 'full' or 'x,y,w,h'"},
                },
            },
        ),
        types.Tool(
            name="screen_describe",
            description="Describe what's visible on the screen using vision analysis.",
            inputSchema={
                "type": "object",
                "properties": {
                    "image_path": {"type": "string", "description": "Path to image (or captures current screen)"},
                    "question": {"type": "string", "description": "What to analyze about the screen"},
                },
            },
        ),
        types.Tool(
            name="active_app",
            description="Get the currently active (frontmost) application and window.",
            inputSchema={"type": "object", "properties": {}},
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
    if name == "screen_capture":
        return await _capture(args)
    elif name == "screen_ocr":
        return await _ocr(args)
    elif name == "screen_describe":
        return await _describe(args)
    elif name == "active_app":
        return await _active_app()
    return f"Unknown tool: {name}"


async def _capture(args: dict) -> str:
    output = args.get("output_path", os.path.join(tempfile.gettempdir(), "jarvis_screenshot.png"))
    region = args.get("region", "full")

    if region == "full":
        cmd = f"screencapture -x {output}"
    elif region == "window":
        cmd = f"screencapture -x -w {output}"
    else:
        cmd = f"screencapture -x -R{region} {output}"

    proc = await asyncio.create_subprocess_shell(
        cmd, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE
    )
    await proc.communicate()
    return f"Screenshot saved to {output}"


async def _ocr(args: dict) -> str:
    image_path = args.get("image_path")
    if not image_path:
        # Capture screen first
        image_path = os.path.join(tempfile.gettempdir(), "jarvis_ocr_capture.png")
        region = args.get("region", "full")
        if region == "full":
            cmd = f"screencapture -x {image_path}"
        else:
            cmd = f"screencapture -x -R{region} {image_path}"
        proc = await asyncio.create_subprocess_shell(
            cmd, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE
        )
        await proc.communicate()

    # Use macOS Vision framework via swift CLI
    swift_script = f'''
import Foundation
import Vision

let imageURL = URL(fileURLWithPath: "{image_path}")
guard let imageData = try? Data(contentsOf: imageURL),
      let image = NSImage(data: imageData),
      let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {{
    print("Failed to load image")
    exit(1)
}}

let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
try handler.perform([request])

let results = request.results ?? []
for observation in results {{
    if let candidate = observation.topCandidates(1).first {{
        print(candidate.string)
    }}
}}
'''
    # For now, use a simpler approach with shortcuts
    proc = await asyncio.create_subprocess_shell(
        f'shortcuts run "OCR" -i "{image_path}" 2>/dev/null || echo "OCR not available. Install an OCR shortcut or use screen_describe instead."',
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, _ = await proc.communicate()
    return stdout.decode("utf-8", errors="replace") or "OCR completed but no text detected"


async def _describe(args: dict) -> str:
    image_path = args.get("image_path")
    if not image_path:
        image_path = os.path.join(tempfile.gettempdir(), "jarvis_describe_capture.png")
        proc = await asyncio.create_subprocess_shell(
            f"screencapture -x {image_path}",
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        await proc.communicate()

    question = args.get("question", "Describe what you see on the screen")
    return f"Screen captured to {image_path}. Vision analysis requires an LLM with vision capabilities. Question: {question}"


async def _active_app() -> str:
    proc = await asyncio.create_subprocess_exec(
        "osascript", "-e",
        'tell application "System Events" to return name of first process whose frontmost is true',
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, _ = await proc.communicate()
    return stdout.decode("utf-8", errors="replace").strip() or "Unknown"


async def main():
    async with stdio_server() as (read_stream, write_stream):
        await server.run(read_stream, write_stream, server.create_initialization_options())


if __name__ == "__main__":
    asyncio.run(main())
