# Contributing to JARVIS

Thanks for your interest in contributing. This document covers how to set up the project, make changes, and submit them.

## Table of Contents

- [Code of Conduct](#code-of-conduct)
- [Ways to Contribute](#ways-to-contribute)
- [Development Setup](#development-setup)
- [Project Structure](#project-structure)
- [Making Changes](#making-changes)
- [Pull Request Process](#pull-request-process)
- [Style Guides](#style-guides)

## Code of Conduct

This project follows a [Code of Conduct](CODE_OF_CONDUCT.md). By participating, you agree to uphold it.

## Ways to Contribute

### Reporting Bugs

Before filing, check existing issues to avoid duplicates.

Include:

- **macOS version** (e.g., macOS 26 Tahoe)
- **Hardware** (e.g., M1 MacBook Pro)
- **Ollama version** and models installed
- **Steps to reproduce**
- **Expected vs. actual behavior**
- **Logs** if available

### Suggesting Features

Open an issue describing the feature, the problem it solves, and any design ideas.

### Contributing Code

1. Look for issues labeled `good first issue` or `help wanted`
2. Comment on the issue to claim it
3. Fork, branch, code, test, submit a PR

### Improving Documentation

Typo fixes, better explanations, new examples — all welcome.

## Development Setup

### Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| macOS | 26 (Tahoe)+ | Target platform |
| Xcode | 26+ | Swift 6.2 compilation |
| Python | 3.12+ | Backend runtime |
| Ollama | latest | Local LLM inference |
| Git | 2.30+ | Version control |

### Clone and Setup

```bash
git clone https://github.com/YOUR_USERNAME/jarvis.git
cd jarvis

# Backend deps (one-time)
cd Backend
cp .env.example .env
./startup.sh --backend-only
cd ..

# Frontend — open in Xcode and run (⌘R)
open JarvisOS.xcodeproj
```

The backend starts automatically when you launch the app from Xcode. You don't need to run it separately for development.

### Running Tests

```bash
cd Backend
uv run pytest tests/ -v

# Swift build check
swift build
```

## Project Structure

```
jarvis/
├── Sources/JarvisOS/       # Swift/SwiftUI frontend
│   ├── Views/              #   SwiftUI views (Chat, Settings, Onboarding, etc.)
│   ├── ViewModels/         #   ChatViewModel (MVVM)
│   ├── Services/           #   BackendManager, BackendService, StreamingService
│   ├── Managers/           #   SettingsManager, KeyboardShortcutManager
│   ├── Models/             #   Data models
│   └── DesignSystem/       #   Colors, typography, spacing, animations
├── Backend/                # Python/FastAPI backend
│   ├── jarvis/
│   │   ├── agent/          #   DeepAgents + LangGraph agent
│   │   ├── api/            #   REST + SSE endpoints
│   │   ├── config/         #   Settings and constants
│   │   ├── db/             #   SQLite via SQLAlchemy
│   │   ├── mcp/            #   MCP servers (macOS, screen, git) + tool defs
│   │   ├── services/       #   Conversation service, provider resolution
│   │   └── utils/          #   Logging
│   └── skills/             #   Skill definitions (.skill.md)
├── docs/                   # Documentation
└── scripts/                # Build and signing scripts
```

## Making Changes

### Branch Naming

```
feat/add-voice-input
fix/backend-crash-on-disconnect
docs/update-architecture
refactor/simplify-streaming
```

### Commit Messages

Follow [Conventional Commits](https://www.conventionalcommits.org/):

```
feat: add voice input support
fix: backend crash when SSE stream disconnects
docs: update architecture docs
refactor: simplify SSE event handling
chore: update dependencies
test: add conversation service tests
```

### Keep PRs Focused

- One feature or fix per PR
- Add tests for new backend functionality
- Update docs if behavior changes
- Don't break existing tests

## Pull Request Process

1. Fork the repo and branch from `main`
2. Make your changes
3. Test locally
4. Update docs if needed
5. Submit a PR with a clear description
6. Respond to review feedback

### PR Description

```markdown
## What
Brief description.

## Why
Why this change?

## How
Implementation approach.

## Testing
How you tested it.
```

## Style Guides

### Swift (Frontend)

- Swift 6.2 with strict concurrency enabled
- Follow [Swift API Design Guidelines](https://swift.org/documentation/api-design-guidelines/)
- `@MainActor` for UI code
- `async/await` over closures for async work
- MVVM — Views bind to ViewModels, ViewModels call Services

### Python (Backend)

- Python 3.12+ with type hints
- Format with `ruff` — `uv run ruff check .` and `uv run ruff format .`
- PEP 8 naming
- `async/await` for I/O
- Pydantic models for request/response schemas

### General

- No hardcoded secrets or API keys
- Keep functions small
- Self-documenting code over comments
