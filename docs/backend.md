# Backend

The JARVIS backend is a FastAPI application that handles AI inference, tool execution, and conversation persistence. It runs as a subprocess managed by the Swift frontend.

## Structure

```
Backend/
├── jarvis/
│   ├── __init__.py
│   ├── __main__.py           # python -m jarvis entry point
│   ├── main.py               # FastAPI app, lifespan, route registration
│   │
│   ├── agent/
│   │   ├── deep_agent.py     # Agent factory — compiles and caches per model config
│   │   ├── streaming.py      # SSE event generator
│   │   ├── checkpointing.py  # LangGraph state persistence (SQLite)
│   │   ├── hitl_manager.py   # HITL approval queue
│   │   └── prompts.py        # System prompt = AGENTS.md + all skills + timestamp
│   │
│   ├── api/
│   │   ├── health.py         # GET /health
│   │   ├── chat.py           # POST /chat/send + GET /chat/events/{id} (SSE)
│   │   ├── conversations.py  # CRUD
│   │   ├── hitl.py           # POST /hitl/respond
│   │   ├── settings.py       # GET/PUT /settings
│   │   ├── models.py         # GET /models
│   │   └── onboarding.py     # POST /onboarding/complete
│   │
│   ├── config/
│   │   ├── settings.py       # Pydantic-Settings (JARVIS_ env prefix)
│   │   └── constants.py      # SSE event types, DANGEROUS_TOOLS, token limits
│   │
│   ├── db/
│   │   ├── engine.py         # SQLAlchemy async engine (aiosqlite)
│   │   └── models.py         # ORM models
│   │
│   ├── mcp/
│   │   ├── server_manager.py # Registers 3 MCP servers: macos, screen, git
│   │   ├── tool_wrapper.py   # MCP tools → LangChain StructuredTool
│   │   ├── servers/          # macos_server.py, screen_server.py, git_server.py
│   │   └── tools/            # Tool implementations
│   │       ├── filesystem/   # read_file, write_file, edit_file, list_directory, etc.
│   │       ├── coding/       # code_search, project analysis
│   │       ├── web/          # web_search, web_parse, web_fetch
│   │       ├── macos/        # applescript, jxa, system, clipboard, window, media, etc.
│   │       ├── screen/       # capture, ocr, describe, active_app
│   │       └── macos_apps/   # calendar, contacts, mail, messages, notes, reminders
│   │
│   ├── services/
│   │   ├── conversation.py   # Conversation CRUD + message history
│   │   └── provider.py       # Model string construction, provider env setup
│   │
│   └── utils/
│       └── logging.py
│
├── skills/                   # 7 skill files loaded into system prompt
│   ├── main.skill.md
│   ├── coding.skill.md
│   ├── macos.skill.md
│   ├── macos-automation.skill.md
│   ├── file-management.skill.md
│   ├── git-workflow.skill.md
│   └── web_research.skill.md
│
├── tests/
├── .env.example
├── pyproject.toml
└── startup.sh
```

## How It Runs

The backend is **not** started manually in production. The Swift frontend's `BackendManager` launches `startup.sh` as a subprocess, which creates a venv if needed, installs dependencies, and runs:

```bash
exec uvicorn jarvis.main:app --host 127.0.0.1 --port 8008
```

For development, you can run it directly:

```bash
cd Backend
source .venv/bin/activate
uvicorn jarvis.main:app --host 127.0.0.1 --port 8008 --reload
```

Interactive API docs are at `http://127.0.0.1:8008/docs` when running.

## Agent System

### Compilation and Caching

`deep_agent.py` creates a DeepAgents agent for each unique `provider:model` combination. Once compiled, it's cached in `_agent_cache`. Different conversations share the same agent instance but are isolated via LangGraph's `thread_id` + checkpointer.

### System Prompt

`prompts.py` builds the system prompt by concatenating:
1. The current working directory
2. Contents of `Backend/AGENTS.md`
3. All `.skill.md` files from `Backend/skills/`
4. Current timestamp

### Thinking Models

Models matching patterns in `THINKING_MODEL_PATTERNS` (e.g., `qwen3`, `deepseek-r1`) get special handling:
- Ollama: `reasoning=True` parameter
- Anthropic: `thinking={"type": "enabled", "budget_tokens": 10000}`

### MCP Servers

Three MCP servers are registered in `server_manager.py`:

| Server | Tools |
|--------|-------|
| **macos** | `run_applescript`, `run_jxa`, `open_app`, `close_app`, `system_info`, `clipboard_read`, `clipboard_write`, `notification_send`, `calendar_manage`, `reminders_manage`, `active_app` |
| **screen** | `screen_capture`, `screen_ocr`, `screen_describe`, `active_app` |
| **git** | `git_status`, `git_diff`, `git_log`, `git_commit`, `git_branch`, `git_checkout`, `project_analyze` |

Additional tools come from DeepAgents built-ins (`ls`, `read_file`, `write_file`, `edit_file`, `glob`, `grep`, `execute`) and the tool definitions in `mcp/tools/`.

## API Endpoints

| Method | Path | Description |
|--------|------|-------------|
| GET | `/health` | Health check |
| POST | `/onboarding/complete` | Complete first-run setup |
| GET | `/conversations` | List conversations |
| POST | `/conversations` | Create conversation |
| GET | `/conversations/{id}` | Get conversation with messages |
| DELETE | `/conversations/{id}` | Delete conversation |
| POST | `/chat/send` | Send message (triggers agent in background) |
| GET | `/chat/events/{id}` | SSE stream for a conversation |
| POST | `/hitl/respond` | Approve or reject a HITL request |
| GET | `/settings` | Get current settings |
| PUT | `/settings` | Update settings |
| GET | `/models` | List available models from configured providers |

## SSE Event Types

Defined in `config/constants.py`:

| Event | Purpose |
|-------|---------|
| `token` | Content text |
| `thinking` | Reasoning tokens |
| `tool_call_start` | Tool execution starting |
| `tool_call_progress` | Tool execution progress |
| `tool_call_end` | Tool execution finished |
| `subagent_start` / `subagent_end` | Subagent delegation |
| `plan_update` | Plan changes |
| `hitl_request` | Awaiting user approval |
| `status` | Phase/status updates |
| `error` | Error |
| `done` | Stream complete |
| `heartbeat` | Keep-alive |

## Tests

```bash
cd Backend
uv run pytest tests/ -v
```

## Linting

```bash
cd Backend
uv run ruff check .
uv run ruff format .
```

## Dependencies

See `pyproject.toml` for the full list. Key packages:

| Package | Purpose |
|---------|---------|
| fastapi | Web framework |
| uvicorn | ASGI server |
| deepagents | Agent orchestration |
| langchain / langgraph | LLM + agent graphs |
| sqlalchemy + aiosqlite | Async SQLite |
| pydantic / pydantic-settings | Config + validation |
| mcp | Model Context Protocol |
| httpx | HTTP client |
| tavily-python | Web search |
