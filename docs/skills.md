# Skill System

Skills are Markdown files (`.skill.md`) in `Backend/skills/` that get injected into the agent's system prompt at startup. They define domain-specific instructions that shape how the agent handles different types of tasks.

## How It Works

1. On agent startup, `prompts.py` reads every `.skill.md` file from the skills directory
2. Their contents are concatenated into the system prompt alongside `AGENTS.md`
3. The agent follows skill instructions when deciding how to approach tasks
4. All skills are active at all times — there's no per-conversation skill selection

## Built-in Skills

### `main.skill.md`

Core orchestration: task routing, multi-step planning, context management, error recovery.

### `coding.skill.md`

Code generation, editing, review. Multi-language support, project convention awareness.

### `macos.skill.md`

Shell commands, AppleScript/JXA execution, app-specific automation (Calendar, Reminders, etc.), system preferences.

### `macos-automation.skill.md`

Extended macOS capabilities: multi-app workflows, system-level operations, network and Bluetooth.

### `file-management.skill.md`

Reading, writing, editing files. Directory traversal, glob patterns, grep. Safe modification practices.

### `git-workflow.skill.md`

Repository status/history, branching, commits, conflict resolution.

### `web_research.skill.md`

Search query formulation, result synthesis, source attribution, multi-step research.

## Creating a Custom Skill

Create a `.skill.md` file in `Backend/skills/`:

```markdown
# My Custom Skill

## Task Handling
- When the user asks about [topic], always [behavior]
- Prefer [approach A] over [approach B]

## Constraints
- Never [prohibited action]
- Always verify [condition] before proceeding
```

Skills are loaded at startup, so restart the backend to pick up changes. If the frontend is running, it will restart the backend automatically when you relaunch.

## Tips

- Be specific — vague instructions lead to inconsistent behavior
- Use imperatives — "Always check file existence before writing" not "It would be nice to check"
- Include constraints — define what the agent should not do
- One domain per file — avoid overlap between skills
