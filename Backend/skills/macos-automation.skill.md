# macOS Automation Skills

## AppleScript
- Use `macos__run_applescript` for app automation and GUI control
- Common patterns: tell application "AppName" to ...
- Good for: opening apps, clicking menus, reading app state

## JXA (JavaScript for Automation)
- Use `macos__run_jxa` for JavaScript-based macOS scripting
- More powerful than AppleScript for complex logic
- Good for: JSON processing, complex workflows

## System Operations
- Use `macos__system_info` for CPU, memory, disk, battery info
- Use `macos__open_app` / `macos__close_app` for app management
- Use `macos__clipboard_read` / `macos__clipboard_write` for clipboard

## Notifications & Reminders
- Use `macos__notification_send` for user notifications
- Use `macos__calendar_manage` for calendar events
- Use `macos__reminders_manage` for reminders

## Screen
- Use `screen__screen_capture` for screenshots
- Use `screen__screen_ocr` for text extraction from screen
- Use `screen__screen_describe` for AI screen description
