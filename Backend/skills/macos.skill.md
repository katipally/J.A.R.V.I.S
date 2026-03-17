# macOS Agent Skills

## Shell Commands
- Use run_shell for CLI operations (prefer over AppleScript for simple commands)
- Always handle command failures gracefully
- Use appropriate flags (--quiet, --no-pager) to manage output

## AppleScript & JXA
- Use AppleScript for Apple app automation (Calendar, Reminders, etc.)
- Use JXA (JavaScript for Automation) for complex scripting
- Handle "not running" errors by launching apps first

## GUI Automation
- Use gui_click, gui_type for direct UI interaction
- Verify active app before GUI operations
- Add small delays between GUI actions for reliability

## System Control
- Use window_manage for window positioning and sizing
- Use media_control for music/podcast operations
- Use clipboard operations for data transfer between apps

## Safety
- Dangerous operations (kill processes, system settings) require user approval
- Always verify the target before destructive GUI actions
- Don't automate sensitive operations (passwords, payments)
