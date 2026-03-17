# Configuration Reference

## Environment Variables (Backend)

All backend configuration uses environment variables with the `JARVIS_` prefix (via Pydantic-Settings). Define them in `Backend/.env`.

### Server

| Variable | Default | Description |
|----------|---------|-------------|
| `JARVIS_HOST` | `127.0.0.1` | Server bind address |
| `JARVIS_PORT` | `8008` | Server port |
| `JARVIS_DEBUG` | `false` | Enable debug mode |

### LLM Providers

| Variable | Default | Description |
|----------|---------|-------------|
| `JARVIS_DEFAULT_PROVIDER` | — | Provider name (`ollama`, `openai`, `anthropic`, `google`). `.env.example` suggests `ollama`. |
| `JARVIS_DEFAULT_MODEL` | — | Model identifier. `.env.example` suggests `qwen3:thinking`. |
| `JARVIS_OLLAMA_URL` | `http://localhost:11434` | Ollama API URL |
| `JARVIS_OPENAI_API_KEY` | — | OpenAI API key |
| `JARVIS_ANTHROPIC_API_KEY` | — | Anthropic API key |
| `JARVIS_GOOGLE_API_KEY` | — | Google AI API key |
| `JARVIS_TAVILY_API_KEY` | — | Tavily web search API key |

### Context Management

| Variable | Default | Description |
|----------|---------|-------------|
| `JARVIS_CONTEXT_THRESHOLD` | `0.85` | Context window usage threshold for summarization |
| `JARVIS_MAX_TOOL_CALLS_PER_TURN` | `50` | Maximum tool calls per agent turn |
| `JARVIS_DEFAULT_CONTEXT_LENGTH` | `32768` | Default context window size (tokens) |

### Other

| Variable | Default | Description |
|----------|---------|-------------|
| `JARVIS_MEMORY_ENABLED` | `true` | Enable memory features (currently runtime-only via LangGraph InMemoryStore) |
| `JARVIS_SKILLS_DIR` | `skills` | Directory containing `.skill.md` files |
| `JARVIS_LOG_LEVEL` | `INFO` | Log level (`DEBUG`, `INFO`, `WARNING`, `ERROR`) |

## Frontend Settings (UserDefaults)

Managed via the Settings panel. Key entries:

| Key | Default | Description |
|-----|---------|-------------|
| `jarvis.settings.autoStartBackend` | `true` | Auto-start backend on launch |
| `jarvis.settings.activeProvider` | `"ollama"` | Current LLM provider |
| `jarvis.settings.activeModel` | `""` | Current model identifier |
| `jarvis.settings.temperature` | `0.7` | Model temperature |
| `jarvis.settings.reasoningEffort` | `"medium"` | Reasoning effort level |
| `jarvis.settings.autoExtractMemories` | `true` | Auto-extract memories from conversations |
| `jarvis.settings.launchAtLogin` | `false` | Launch at macOS login |
| `jarvis.settings.logLevel` | `"info"` | Backend log level override |
| `jarvis.settings.debugMode` | `false` | Debug mode |
| `jarvis.feedback.hapticsEnabled` | `true` | Enable haptic feedback |
| `jarvis.feedback.soundsEnabled` | `true` | Enable sound effects |
| `jarvis.feedback.notificationsEnabled` | `true` | Enable notifications |
| `jarvis.preferredScreenID` | — | Preferred display for notch |
| `jarvis.onboardingComplete` | `false` | Whether onboarding has been completed |
| `jarvis.chat.lastConversationId` | — | Last active conversation ID |

## Keyboard Shortcuts

| Shortcut | Action |
|----------|--------|
| ⌥ Space | Toggle JARVIS |
| Return | Send message |
| Shift Return | New line in input |
| ⌘ . | Stop AI generation |
| ⌘ Y | Approve HITL request |
| ⌘ N | Reject HITL request |
| ⌘ ⇧ N | New conversation |
| ⌘ Z | Undo last AI action |
| ⌘ ↑ | Scroll to top |
| ⌘ ↓ | Scroll to bottom |

## Data Storage

| Data | Path |
|------|------|
| Database | `~/Library/Application Support/JarvisOS/jarvis.db` |
| Settings | `~/Library/Preferences/com.jarvis.os.plist` (auto-managed by UserDefaults) |
| Backend (bundled) | `JARVIS.app/Contents/Resources/Backend/` |

Logs go to stdout/stderr via Python's `logging` module (visible in Console.app when running from Xcode or via `BackendManager` output).

## Provider Setup

### Ollama (Local)

```bash
brew install ollama
ollama serve
ollama pull qwen3:thinking      # reasoning model
ollama pull qwen3:4b            # fast model
```

No API key needed. All inference stays on your machine.

### OpenAI

1. Get an API key from [platform.openai.com](https://platform.openai.com)
2. Add to `Backend/.env`: `JARVIS_OPENAI_API_KEY=sk-...`
3. Select "OpenAI" as provider in Settings

### Anthropic

1. Get an API key from [console.anthropic.com](https://console.anthropic.com)
2. Add to `Backend/.env`: `JARVIS_ANTHROPIC_API_KEY=sk-ant-...`
3. Select "Anthropic" as provider in Settings

### Google Gemini

1. Get an API key from [aistudio.google.com](https://aistudio.google.com)
2. Add to `Backend/.env`: `JARVIS_GOOGLE_API_KEY=AI...`
3. Select "Google" as provider in Settings
