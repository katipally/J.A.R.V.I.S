"""macOS control tools — shell, GUI, window, system, clipboard, media, and more."""

from jarvis.tools.base import ToolRegistry


def register_macos_tools(registry: ToolRegistry) -> None:
    from jarvis.tools.macos.accessibility import AccessibilityActionTool
    from jarvis.tools.macos.applescript import RunAppleScriptTool
    from jarvis.tools.macos.apps import CloseAppTool, OpenAppTool, SwitchAppTool
    from jarvis.tools.macos.clipboard import ClipboardReadTool, ClipboardWriteTool
    from jarvis.tools.macos.gui import GuiClickTool, GuiDragTool, GuiTypeTool
    from jarvis.tools.macos.input import InputSimulateTool
    from jarvis.tools.macos.jxa import RunJXATool
    from jarvis.tools.macos.media import MediaControlTool
    from jarvis.tools.macos.network import NetworkToolsTool
    from jarvis.tools.macos.notifications import NotificationReadTool, NotificationSendTool
    from jarvis.tools.macos.shell import RunShellTool
    from jarvis.tools.macos.shortcuts import RunShortcutTool
    from jarvis.tools.macos.spotlight import SpotlightSearchTool
    from jarvis.tools.macos.system import SystemInfoTool, SystemSettingsTool
    from jarvis.tools.macos.window import WindowManageTool

    registry.register(RunAppleScriptTool())
    registry.register(RunJXATool())
    registry.register(RunShellTool())
    registry.register(AccessibilityActionTool())
    registry.register(OpenAppTool())
    registry.register(CloseAppTool())
    registry.register(SwitchAppTool())
    registry.register(GuiClickTool())
    registry.register(GuiTypeTool())
    registry.register(GuiDragTool())
    registry.register(WindowManageTool())
    registry.register(SystemSettingsTool())
    registry.register(SystemInfoTool())
    registry.register(ClipboardReadTool())
    registry.register(ClipboardWriteTool())
    registry.register(NotificationSendTool())
    registry.register(NotificationReadTool())
    registry.register(MediaControlTool())
    registry.register(SpotlightSearchTool())
    registry.register(RunShortcutTool())
    registry.register(InputSimulateTool())
    registry.register(NetworkToolsTool())