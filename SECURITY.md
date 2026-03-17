# Security Policy

## Supported Versions

| Version | Supported          |
| ------- | ------------------ |
| 1.x     | :white_check_mark: |

## Reporting a Vulnerability

If you find a security issue, please report it responsibly.

### How to Report

1. **Do not open a public issue.**
2. Open a **private security advisory** on GitHub:
   - Repository → **Security** tab → **Advisories** → **New draft security advisory**

### What to Include

- Description of the vulnerability
- Steps to reproduce
- Potential impact
- Suggested fix (if any)

### Response

- Acknowledgment within 48 hours
- Assessment within 1 week
- Fix timeline communicated after assessment
- Credit in the advisory (unless you prefer anonymity)

## Security Design

### Local-First Processing

- AI inference runs locally via Ollama by default
- Data is not sent to external servers unless the user explicitly configures a cloud provider (OpenAI, Anthropic, Google)
- Conversations are stored in a local SQLite database

### Human-in-the-Loop (HITL)

The following operations require user approval before execution:

- `execute` (shell commands)
- `write_file`, `edit_file`
- `macos__run_applescript`, `macos__run_jxa`
- `git__git_commit`, `git__git_checkout`

This list is defined in `Backend/jarvis/config/constants.py` under `DANGEROUS_TOOLS`.

### API Key Handling

- Keys live in `Backend/.env` (environment variables), never in code or database
- `.env` is excluded from version control via `.gitignore`
- Keys are only sent to their respective provider APIs

### Network Boundaries

- Backend binds to `127.0.0.1:8008` — localhost only
- No external telemetry or analytics

### Runtime

- macOS hardened runtime enabled
- MCP servers (macOS, screen, git) run as managed child processes
- Backend is launched as a subprocess by the Swift frontend via `BackendManager`
