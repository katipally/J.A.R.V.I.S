#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${GREEN}🚀 JarvisOS Backend Startup${NC}"

# Create venv if needed
if [ ! -d ".venv" ]; then
    echo -e "${YELLOW}Creating virtual environment...${NC}"
    python3 -m venv .venv
fi

source .venv/bin/activate

# Install deps if needed
if ! python3 -c "import fastapi" 2>/dev/null; then
    echo -e "${YELLOW}Installing dependencies...${NC}"
    pip install -e "." --quiet
fi

# Check Ollama
if curl -s http://localhost:11434/api/tags > /dev/null 2>&1; then
    echo -e "${GREEN}✅ Ollama running${NC}"
else
    echo -e "${YELLOW}⚠️  Ollama not running — start it with: ollama serve${NC}"
fi

# Prevent stale .pyc files from masking code changes
export PYTHONDONTWRITEBYTECODE=1

# Clean any stale .pyc caches
find "$SCRIPT_DIR/jarvis" -name "__pycache__" -type d -exec rm -rf {} + 2>/dev/null || true

# Start server
echo -e "${GREEN}Starting on http://127.0.0.1:8008${NC}"
exec uvicorn jarvis.main:app --host 127.0.0.1 --port 8008 "$@"
