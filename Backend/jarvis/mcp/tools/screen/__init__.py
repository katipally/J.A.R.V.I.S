"""Screen tools — capture, OCR, describe, active app info."""

from jarvis.tools.base import ToolRegistry


def register_screen_tools(registry: ToolRegistry) -> None:
    from jarvis.tools.screen.active_app import ActiveAppInfoTool
    from jarvis.tools.screen.capture import ScreenCaptureTool
    from jarvis.tools.screen.describe import ScreenDescribeTool
    from jarvis.tools.screen.ocr import ScreenOCRTool

    registry.register(ScreenCaptureTool())
    registry.register(ScreenOCRTool())
    registry.register(ScreenDescribeTool())
    registry.register(ActiveAppInfoTool())