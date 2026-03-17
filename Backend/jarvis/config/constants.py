"""Constants and defaults for Jarvis."""

# Permission levels
PERMISSION_SAFE = "safe"
PERMISSION_MODERATE = "moderate"
PERMISSION_DANGEROUS = "dangerous"

# Tool categories
CATEGORY_MACOS = "macos"
CATEGORY_MACOS_APPS = "macos_apps"
CATEGORY_SCREEN = "screen"
CATEGORY_GIT = "git"
CATEGORY_AGENT = "agent"
CATEGORY_SYSTEM = "system"

# SSE Event types (server → client)
SSE_EVENT_TOKEN = "token"
SSE_EVENT_THINKING = "thinking"
SSE_EVENT_TOOL_CALL_START = "tool_call_start"
SSE_EVENT_TOOL_CALL_PROGRESS = "tool_call_progress"
SSE_EVENT_TOOL_CALL_END = "tool_call_end"
SSE_EVENT_SUBAGENT_START = "subagent_start"
SSE_EVENT_SUBAGENT_END = "subagent_end"
SSE_EVENT_PLAN_UPDATE = "plan_update"
SSE_EVENT_HITL_REQUEST = "hitl_request"
SSE_EVENT_STATUS = "status"
SSE_EVENT_ERROR = "error"
SSE_EVENT_DONE = "done"
SSE_EVENT_HEARTBEAT = "heartbeat"

# Tools that require HITL approval before execution
DANGEROUS_TOOLS = {
    "execute",
    "write_file",
    "edit_file",
    "macos__run_applescript",
    "macos__run_jxa",
    "git__git_commit",
    "git__git_checkout",
}

# Thinking model patterns
THINKING_MODEL_PATTERNS = [
    "qwen3",
    "qwen3.5",
    "deepseek-r1",
    "deepseek-reasoner",
]

# Default token limits
DEFAULT_MAX_OUTPUT_TOKENS = 4096
DEFAULT_SUMMARIZATION_THRESHOLD = 0.85

# Rate limiting
DEFAULT_RATE_LIMIT_WINDOW = 60
DEFAULT_MAX_REQUESTS = 100
