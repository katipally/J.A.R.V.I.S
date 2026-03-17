# Architecture

JARVIS is a dual-process macOS application: a native **Swift/SwiftUI frontend** and a **Python/FastAPI backend**. They communicate over HTTP and Server-Sent Events (SSE), both bound to localhost.

## System Overview

```
┌─────────────────────────────────────────────────────────┐
│                      macOS                              │
│                                                         │
│  ┌──────────────────┐       ┌────────────────────────┐  │
│  │   Swift Frontend  │ HTTP  │    Python Backend      │  │
│  │   (Notch UI)      │◄─────►│    (AI Engine)         │  │
│  │                    │  SSE  │                        │  │
│  │  SwiftUI + AppKit  │       │  FastAPI + Uvicorn     │  │
│  └──────────────────┘       └────────┬───────────────┘  │
│                                      │                  │
│                              ┌───────┴────────┐         │
│                              │                │         │
│                        ┌─────▼─────┐   ┌──────▼──────┐  │
│                        │  Ollama   │   │  SQLite DB  │  │
│                        │  (Local)  │   │  (Local)    │  │
│                        └───────────┘   └─────────────┘  │
│                                                         │
└─────────────────────────────────────────────────────────┘
```

The frontend launches the backend automatically on startup via `BackendManager`. No manual backend management is needed.

## Frontend

### Stack

| Layer | Technology |
|-------|-----------|
| UI Framework | SwiftUI (macOS 26+) |
| App Framework | AppKit (NSWindow, NSApplication) |
| Language | Swift 6.2 with strict concurrency |
| Architecture | MVVM |
| Networking | URLSession + SSE |
| Auto-Update | Sparkle 2.7+ |

### Layout

```
Sources/JarvisOS/
├── JarvisOSApp.swift          # @main entry point
├── AppDelegate.swift          # App lifecycle, event bridges, window management
├── NotchWindow.swift          # Custom NSWindow — borderless overlay
├── NotchView.swift            # Root SwiftUI view inside the notch
├── NotchViewModel.swift       # Notch state machine
├── NotchShape.swift           # Custom Shape for notch clipping
├── NotificationNames.swift    # Notification.Name constants
│
├── DesignSystem/              # Design tokens
│   ├── JarvisColors.swift
│   ├── JarvisTypography.swift
│   ├── JarvisSpacing.swift
│   ├── JarvisAnimation.swift
│   └── JarvisModifiers.swift
│
├── Views/
│   ├── Chat/                  # Message list, bubbles, input
│   ├── Components/            # Shared UI components
│   ├── Effects/               # Glow, particles, shimmer
│   ├── Header/                # Notch header
│   ├── History/               # Conversation history
│   ├── Onboarding/            # First-launch setup
│   ├── QuickActions/          # Quick actions panel
│   ├── Settings/              # Settings views
│   └── Voice/                 # Voice input (placeholder — not yet implemented)
│
├── ViewModels/
│   └── ChatViewModel.swift    # Chat state, streaming, HITL
│
├── Services/
│   ├── BackendConfig.swift    # Base URL: http://127.0.0.1:8008
│   ├── BackendManager.swift   # Launches and monitors the Python backend process
│   ├── BackendService.swift   # HTTP API client
│   ├── StreamingService.swift # SSE event parsing
│   ├── DisplayService.swift   # Multi-display support
│   ├── FeedbackService.swift
│   ├── NotificationService.swift
│   └── PermissionService.swift
│
├── Managers/
│   ├── SettingsManager.swift
│   └── KeyboardShortcutManager.swift
│
└── Models/
    ├── ConversationModel.swift
    ├── DocumentModel.swift
    └── SettingsModel.swift
```

### Notch States

The `NotchViewModel` manages four states:

```
         ⌥Space / hover
  ┌───────┐───────────►┌──────┐
  │Closed │             │ Open │
  └───┬───┘◄────────────└──┬───┘
      │     click outside  │
      │                    │ user types / clicks chat
      │                    ▼
      │              ┌──────────┐
      │              │ Expanded │
      │              └──────────┘
      │                    │
      │   AI processing    ▼
      │              ┌──────────┐
      └──────────────│ Working  │
        completion   └──────────┘
```

### Backend Auto-Launch

`BackendManager` resolves the backend path through an 8-step priority chain:

1. `JARVIS_BACKEND_PATH` environment variable
2. `BackendSourceRoot` from Info.plist (`$(SRCROOT)/Backend` in Xcode)
3. Bundled `.app` resources
4. CWD-relative `Backend/`
5. SPM `.build/` layout
6. Walk-up from executable (DerivedData)
7. Common developer paths (`~/Desktop`, `~/Developer`, `~/Projects`)
8. Fallback: `/usr/local/share/jarvis/Backend`

Once resolved, it launches `startup.sh` and health-polls `http://127.0.0.1:8008/health` until the backend responds.

## Backend

### Stack

| Layer | Technology |
|-------|-----------|
| Web Framework | FastAPI + Uvicorn |
| AI Framework | DeepAgents + LangGraph + LangChain |
| LLM Provider | Ollama (default), OpenAI, Anthropic, Google |
| Database | SQLite via SQLAlchemy + aiosqlite |
| Streaming | Server-Sent Events (SSE) |
| Tools | MCP (Model Context Protocol) |

### Layout

```
Backend/jarvis/
├── main.py                    # FastAPI app, lifespan, route registration
├── agent/
│   ├── deep_agent.py          # Agent factory — compile and cache per model config
│   ├── streaming.py           # SSE event generator
│   ├── checkpointing.py       # LangGraph SQLite checkpointer
│   ├── hitl_manager.py        # HITL approval queue
│   └── prompts.py             # System prompt builder (loads AGENTS.md + skills)
│
├── api/                       # Endpoints
│   ├── health.py              # GET /health
│   ├── chat.py                # POST /chat/send, GET /chat/events/{id}
│   ├── conversations.py       # CRUD
│   ├── hitl.py                # POST /hitl/respond
│   ├── settings.py            # GET/PUT /settings
│   ├── models.py              # GET /models (available models)
│   └── onboarding.py          # POST /onboarding/complete
│
├── config/
│   ├── settings.py            # Pydantic-Settings (env-driven, JARVIS_ prefix)
│   └── constants.py           # SSE events, DANGEROUS_TOOLS, token limits
│
├── db/
│   ├── engine.py              # SQLAlchemy async engine
│   └── models.py              # ORM models
│
├── mcp/
│   ├── server_manager.py      # Registers and manages 3 MCP servers
│   ├── tool_wrapper.py        # MCP tools → LangChain StructuredTool adapter
│   ├── servers/               # macos_server.py, screen_server.py, git_server.py
│   └── tools/                 # Tool implementations (filesystem, coding, web, macos, screen, macos_apps)
│
├── services/
│   ├── conversation.py        # Conversation CRUD + message history
│   └── provider.py            # Provider resolution, model string construction
│
└── utils/
    └── logging.py
```

### Request Flow

```
User sends message
        │
        ▼
┌──────────────┐     POST /chat/send     ┌──────────────┐
│  SwiftUI     │────────────────────────►│  FastAPI      │
│  ChatView    │                         │  chat.py      │
└──────┬───────┘                         └──────┬───────┘
       │                                        │
       │  GET /chat/events/{id}                 │ background task
       │  (SSE stream)                          ▼
       │                                 ┌──────────────┐
       │◄────────────────────────────────│  DeepAgents  │
       │   token / thinking / tool_call  │  Agent       │
       │   events via SSE                └──────┬───────┘
       │                                        │
       │                                        │ tool execution
       │                                        ▼
       │                                 ┌──────────────┐
       │  hitl_request event             │  MCP Tools   │
       │◄────────────────────────────────│  + Built-in  │
       │                                 └──────────────┘
       │
       │  POST /hitl/respond
       │────────────────────► (approve/reject)
```

### Agent Lifecycle

1. `deep_agent.py` compiles a DeepAgents agent for each `provider:model` pair
2. Compiled agents are cached — conversations share agents via different `thread_id` values
3. LangGraph SQLite checkpointer persists conversation state
4. `streaming.py` yields SSE events during processing
5. Tools in `DANGEROUS_TOOLS` trigger HITL — execution pauses until the user approves or rejects

### HITL Flow

```
Agent wants to call a tool
        │
        ▼
  In DANGEROUS_TOOLS? ─── No ──► Execute
        │ Yes
        ▼
  Send hitl_request SSE event
        │
        ▼
  Wait for POST /hitl/respond
        │
   ┌────┴────┐
   ▼         ▼
Approved   Rejected
   │         │
Execute    Skip, inform agent
```

`DANGEROUS_TOOLS` is defined in `Backend/jarvis/config/constants.py`:
- `execute`, `write_file`, `edit_file`
- `macos__run_applescript`, `macos__run_jxa`
- `git__git_commit`, `git__git_checkout`

## Data Storage

| Data | Location | Format |
|------|----------|--------|
| Conversations + messages | `~/Library/Application Support/JarvisOS/jarvis.db` | SQLite |
| Agent runtime state | In-process `InMemoryStore` | LangGraph runtime |
| Agent checkpoints | In-process SQLite checkpointer | LangGraph |
| User settings | `UserDefaults` (frontend) + `.env` (backend) | Key-value |

## Network

All traffic is localhost (`127.0.0.1:8008`):

| Protocol | Direction | Purpose |
|----------|-----------|---------|
| HTTP POST | Frontend → Backend | Send messages, HITL responses, settings |
| HTTP GET | Frontend → Backend | Health, conversations, models |
| SSE | Backend → Frontend | Streaming tokens, tool calls, phases |

External network calls only happen when the user has configured a cloud provider (OpenAI, Anthropic, Google) or uses web search (Tavily).
