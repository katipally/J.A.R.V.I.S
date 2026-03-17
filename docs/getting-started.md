# Getting Started

## Prerequisites

- **macOS 26 (Tahoe)** or later
- **Apple Silicon Mac** (M1/M2/M3/M4)
- **Xcode 26+** with Swift 6.2 (for building from source)
- **Python 3.12+** (for the backend)
- **Ollama** — [Download](https://ollama.com)

## Setup

### 1. Clone

```bash
git clone https://github.com/YOUR_USERNAME/jarvis.git
cd jarvis
```

### 2. Install Ollama and Pull a Model

```bash
brew install ollama
ollama serve
ollama pull qwen3:thinking
```

### 3. Backend Dependencies

```bash
cd Backend
cp .env.example .env
./startup.sh
# This creates a venv, installs dependencies, and starts the server.
# Once you see "Starting on http://127.0.0.1:8008", you can stop it (Ctrl+C).
# The app will auto-start the backend when you launch from Xcode.
```

### 4. Frontend

**Xcode (recommended):**

```bash
cd ..
open JarvisOS.xcodeproj
# Select JarvisOS scheme → My Mac → ⌘R
```

**Swift Package Manager:**

```bash
swift build
swift run JarvisOS
```

**Make:**

```bash
make build     # debug build
make release   # release build
make bundle    # create .app bundle at build/JarvisOS.app
```

### 5. First Launch

The app will:

1. Auto-start the Python backend as a subprocess
2. Show an onboarding flow (provider selection, model setup, permissions)
3. Wait for the backend to report healthy

After onboarding, press **⌥ Space** to toggle the notch UI.

## Configuration

Edit `Backend/.env` to customize. All variables use the `JARVIS_` prefix:

```bash
JARVIS_DEFAULT_PROVIDER=ollama
JARVIS_DEFAULT_MODEL=qwen3:thinking
JARVIS_OLLAMA_URL=http://localhost:11434

# Optional — leave empty for local-only usage
JARVIS_OPENAI_API_KEY=
JARVIS_ANTHROPIC_API_KEY=
JARVIS_GOOGLE_API_KEY=
```

Full list in [Configuration](configuration.md).

## Recommended Models

| Use Case | Provider | Model |
|----------|----------|-------|
| General reasoning | Ollama | `qwen3:thinking` |
| Fast responses | Ollama | `qwen3:4b` |
| Vision | Ollama | `llava` |
| Best quality | Anthropic | `claude-sonnet-4-20250514` |
| Fast cloud | OpenAI | `gpt-4o-mini` |

## Usage

| Shortcut | Action |
|----------|--------|
| ⌥ Space | Toggle JARVIS |
| ⌘ . | Stop generation |
| ⌘ Y | Approve HITL request |
| ⌘ N | Reject HITL request |
| ⌘ ⇧ N | New conversation |
| ⌘ Z | Undo last AI action |
| ⌘ ↑ / ↓ | Scroll to top / bottom |

## Troubleshooting

### Backend won't start

```bash
# Check if the port is in use
lsof -i :8008

# Check Ollama is running
curl http://localhost:11434/api/tags

# Check Python version
python3 --version  # needs 3.12+

# Manual install
cd Backend
python3 -m venv .venv
source .venv/bin/activate
pip install -e .
```

### Frontend build errors

```bash
swift package clean
rm -rf DerivedData/
swift build
```

### Models not appearing

```bash
ollama serve        # make sure it's running
ollama list         # see installed models
ollama pull qwen3:thinking
```

## Next Steps

- [Architecture](architecture.md) — system design
- [Backend](backend.md) — backend internals
- [Frontend](frontend.md) — frontend internals
- [Skills](skills.md) — customizing agent behavior
- [Configuration](configuration.md) — all config options
