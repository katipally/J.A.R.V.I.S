# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.0] — 2026-03-15

### Added

- macOS notch UI — SwiftUI + AppKit overlay with state machine (closed/open/expanded/working)
- AI agent backend — DeepAgents + LangGraph + LangChain with FastAPI
- 75+ tools — file ops, shell execution, macOS automation, git, web search, screen capture
- Human-in-the-loop (HITL) approval for destructive operations
- Multi-provider support — Ollama (local), OpenAI, Anthropic, Google Gemini
- Thinking model support for Qwen3 and DeepSeek-R1
- Conversation persistence via SQLite (SQLAlchemy + aiosqlite)
- 3 MCP servers — macOS, screen, git
- 7 agent skills — main, coding, macOS, macOS automation, file management, git, web research
- SSE-based real-time streaming with thinking tokens, tool call events, and progress
- Working state animation showing live AI activity in the notch
- Quick actions panel
- Keyboard shortcuts (⌥Space toggle, ⌘. stop, ⌘Y/⌘N HITL approve/reject)
- Onboarding flow for first-time setup
- Settings panel for provider and model configuration
- Auto-update via Sparkle
- Backend auto-launch from Swift frontend via BackendManager
