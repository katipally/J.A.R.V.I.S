"""macOS Apps tools — Calendar, Reminders, Contacts, Notes, Mail, Messages."""

from jarvis.tools.base import ToolRegistry


def register_macos_app_tools(registry: ToolRegistry) -> None:
    from jarvis.tools.macos_apps.calendar import CalendarManageTool
    from jarvis.tools.macos_apps.contacts import ContactsManageTool
    from jarvis.tools.macos_apps.mail import MailComposeTool, MailReadTool
    from jarvis.tools.macos_apps.messages import MessagesSendTool
    from jarvis.tools.macos_apps.notes import NotesManageTool
    from jarvis.tools.macos_apps.reminders import RemindersManageTool

    registry.register(CalendarManageTool())
    registry.register(RemindersManageTool())
    registry.register(ContactsManageTool())
    registry.register(NotesManageTool())
    registry.register(MailComposeTool())
    registry.register(MailReadTool())
    registry.register(MessagesSendTool())