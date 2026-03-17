<div align="center">

# JARVIS

**A privacy-first AI assistant that lives in your Mac's notch.**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-26%20Tahoe+-black?logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.2-orange?logo=swift)](https://swift.org)
[![Python](https://img.shields.io/badge/Python-3.12+-3776AB?logo=python&logoColor=white)](https://python.org)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)

[Getting Started](docs/getting-started.md) · [Documentation](docs/) · [Contributing](CONTRIBUTING.md) · [Report Bug](.github/ISSUE_TEMPLATE/bug_report.md) · [Request Feature](.github/ISSUE_TEMPLATE/feature_request.md)

</div>

---

## What is JARVIS?

JARVIS is an open-source, privacy-first AI assistant for macOS that lives inside your Mac's display notch. It pairs a native SwiftUI frontend with a Python AI backend, giving you a local-first desktop assistant that keeps your data on your machine.

It runs AI models locally using [Ollama](https://ollama.com) — your conversations, files, and data never leave your Mac. If you need cloud-level model quality, optional support for OpenAI, Anthropic, and Google Gemini is built in.

The backend starts automatically when you launch the app. No terminal commands, no manual setup beyond initial configuration.

### Highlights

- **Lives in the notch** — native macOS overlay that sits in your display notch
- **Privacy-first** — all inference runs locally via Ollama by default
- **75+ tools** — file operations, shell, git, web search, macOS automation, screen capture
- **Human-in-the-loop** — destructive operations need your approval before they run
- **Extensible** — custom skills and MCP (Model Context Protocol) tools

## Features

### AI & Models

- Local inference via Ollama — nothing leaves your Mac
- Multi-provider: Ollama, OpenAI, Anthropic, Google Gemini
- Thinking model support (Qwen3, DeepSeek-R1) with reasoning token display
- Agent orchestration via DeepAgents + LangGraph + LangChain
- Context management with automatic summarization at configurable thresholds

### Tools

- **File operations** — read, write, edit, search, glob, list directories
- **Shell execution** — run terminal commands (requires HITL approval)
- **macOS automation** — AppleScript & JXA for controlling system apps
- **macOS apps** — manage Calendar, Reminders, Contacts, Mail, Notes, Messages
- **Git** — status, diff, log, commit, branch, checkout, project analysis
- **Web search** — Tavily-powered web research
- **Screen capture** — screenshot, OCR, screen description
- **MCP servers** — 3 built-in servers (macOS, screen, git) with the ability to add more

### Interface

- Native SwiftUI notch overlay with state machine (closed → open → expanded → working)
- Markdown rendering and syntax-highlighted code blocks in chat
- Real-time SSE streaming — see thinking tokens, tool calls, and progress live
- Animated working state showing what JARVIS is doing while processing
- Quick actions panel for common operations
- Full keyboard navigation
- Dark and light mode (follows system)

### Security

- Human-in-the-loop (HITL) — file writes, shell commands, git commits need explicit approval
- Backend binds to `127.0.0.1` only — not accessible from the network
- No telemetry, no analytics, no data collection
- Hardened runtime with macOS app sandbox protections

## Architecture

```
┌──────────────────────┐         ┌──────────────────────────┐
│   Swift Frontend     │  HTTP   │     Python Backend       │
│   (Notch UI)         │◄───────►│     (AI Engine)          │
│                      │  SSE    │                          │
│   SwiftUI + AppKit   │         │   FastAPI + DeepAgents   │
│   macOS 26+          │         │   LangGraph + LangChain  │
└──────────────────────┘         └─────────┬────────────────┘
                                           │
                                    ┌──────┴──────┐
                                    │             │
                              ┌─────▼─────┐ ┌────▼──────┐
                              │  Ollama   │ │  SQLite   │
                              │  (Local)  │ │  (Local)  │
                              └───────────┘ └───────────┘
```

| Component | Technology | Role |
|-----------|-----------|------|
| **Frontend** | Swift 6.2 / SwiftUI / AppKit | Native notch UI, state management |
| **Backend** | Python 3.12 / FastAPI / Uvicorn | AI engine, API, tool execution |
| **Agent** | DeepAgents + LangGraph + LangChain | Tool-using agent orchestration |
| **LLM** | Ollama (default, local) | Model inference |
| **Database** | SQLite via SQLAlchemy + aiosqlite | Conversations, messages |
| **Tools** | MCP (Model Context Protocol) | Extensible tool system |

The frontend auto-launches the backend as a subprocess — no manual backend management needed.

> Full details in [Architecture](docs/architecture.md).

## Getting Started

### Prerequisites

- **macOS 26 (Tahoe)** or later
- **Apple Silicon Mac** (M1/M2/M3/M4)
- [**Ollama**](https://ollama.com) installed and running

### For Development

You also need:

- **Xcode 26+** (Swift 6.2)
- **Python 3.12+**

### Setup

```bash
git clone https://github.com/YOUR_USERNAME/jarvis.git
cd jarvis

# Backend dependencies (one-time)
cd Backend
cp .env.example .env
./startup.sh --backend-only   # installs deps, then exit
cd ..

# Open in Xcode and run (⌘R)
open JarvisOS.xcodeproj
```

When you hit Run in Xcode, the app launches and auto-starts the backend. No need to run the backend manually.

### Using Make

```bash
make backend-setup    # install backend dependencies
make build            # build Swift frontend (debug)
make release          # build Swift frontend (release)
make test-backend     # run backend tests
make bundle           # create distributable .app
```

> Full setup details in [Getting Started](docs/getting-started.md).

## Usage

### Keyboard Shortcuts

| Shortcut | Action |
|----------|--------|
| **⌥ Space** | Toggle JARVIS |
| **⌘ .** | Stop current AI generation |
| **⌘ Y** | Approve HITL request |
| **⌘ N** | Reject HITL request |
| **⌘ ⇧ N** | New conversation |
| **⌘ Z** | Undo last AI action |
| **⌘ ↑ / ↓** | Scroll to top / bottom |

### What it does

```
> List all Swift files in this project
> Create a Python script that parses CSV and outputs JSON
> Open Calendar and add a meeting for tomorrow at 2pm
> What's in my Downloads folder?
> Commit these changes with a descriptive message
> Take a screenshot and describe what's on screen
```

## Configuration

Configuration lives in `Backend/.env` (env vars with `JARVIS_` prefix):

```bash
JARVIS_DEFAULT_PROVIDER=ollama
JARVIS_DEFAULT_MODEL=qwen3:thinking
JARVIS_OLLAMA_URL=http://localhost:11434

# Optional cloud providers
JARVIS_OPENAI_API_KEY=
JARVIS_ANTHROPIC_API_KEY=
JARVIS_GOOGLE_API_KEY=
```

> Full reference in [Configuration](docs/configuration.md).

## Documentation

| Document | Description |
|----------|-------------|
| [Getting Started](docs/getting-started.md) | Setup and installation |
| [Architecture](docs/architecture.md) | System design and data flow |
| [Backend](docs/backend.md) | Python backend internals |
| [Frontend](docs/frontend.md) | Swift/SwiftUI frontend internals |
| [Skills](docs/skills.md) | Agent skill system |
| [Configuration](docs/configuration.md) | All config options |

## Contributing

Contributions are welcome — bug reports, feature ideas, docs fixes, or code. See the [Contributing Guide](CONTRIBUTING.md) for how to get started.

```bash
git checkout -b feat/your-feature
# make changes
git commit -m "feat: description"
git push origin feat/your-feature
# open a PR
```

Look for issues labeled [`good first issue`](../../labels/good%20first%20issue) if you want a starting point.

## Project Structure

```
jarvis/
├── Sources/JarvisOS/        # Swift/SwiftUI frontend
│   ├── Views/               #   Chat, Settings, Onboarding, QuickActions, etc.
│   ├── ViewModels/          #   ChatViewModel (MVVM)
│   ├── Services/            #   BackendManager, BackendService, StreamingService
│   ├── Managers/            #   SettingsManager, KeyboardShortcutManager
│   ├── DesignSystem/        #   Colors, typography, spacing, animations
│   └── Models/              #   Conversation, Document, Settings models
├── Backend/                 # Python/FastAPI backend
│   ├── jarvis/
│   │   ├── agent/           #   DeepAgents + LangGraph agent factory
│   │   ├── api/             #   REST + SSE endpoints
│   │   ├── config/          #   Pydantic settings, constants
│   │   ├── db/              #   SQLite via SQLAlchemy
│   │   ├── mcp/             #   MCP servers (macOS, screen, git) + tools
│   │   └── services/        #   Conversation service, provider resolution
│   └── skills/              #   7 skill definition files
├── docs/                    # Project documentation
├── scripts/                 # Build and codesign scripts
└── .github/                 # Issue templates, PR template
```

## Tech Stack

| Layer | Technologies |
|-------|-------------|
| **Frontend** | Swift 6.2, SwiftUI, AppKit, Combine, Sparkle |
| **Backend** | Python 3.12, FastAPI, Uvicorn, Pydantic |
| **AI/Agent** | DeepAgents, LangGraph, LangChain, MCP |
| **Providers** | Ollama, OpenAI, Anthropic, Google Gemini |
| **Database** | SQLite, SQLAlchemy, aiosqlite |
| **Tooling** | Ruff, Pytest, Swift Package Manager, Xcode |

## Roadmap

- [ ] Voice input / output
- [ ] Plugin system for community tools
- [ ] Multi-agent collaboration workflows
- [ ] Persistent cross-session memory
- [ ] Deeper Calendar and Reminders integration
- [ ] Custom shortcut configuration UI

## Security

Found a vulnerability? See the [Security Policy](SECURITY.md) for how to report it responsibly.

## License

MIT — see [LICENSE](LICENSE).

## Acknowledgments

- [Ollama](https://ollama.com) — local LLM inference
- [LangChain](https://langchain.com) / [LangGraph](https://langchain-ai.github.io/langgraph/) — LLM and agent framework
- [DeepAgents](https://github.com/deepagents/deepagents) — agent orchestration
- [FastAPI](https://fastapi.tiangolo.com) — Python web framework
- [Sparkle](https://sparkle-project.org) — macOS auto-updates

---

<div align="center">

**Built for the Mac.**

[Back to top](#jarvis)

</div>
