"""System prompt builder — loads AGENTS.md and inlines skill files."""

import logging
from pathlib import Path
from typing import Optional

logger = logging.getLogger("jarvis.prompts")

BACKEND_DIR = Path(__file__).parent.parent.parent  # Backend/
AGENTS_MD_PATH = BACKEND_DIR / "AGENTS.md"
SKILLS_DIR = BACKEND_DIR / "skills"


def load_agents_md() -> str:
    """Load the global AGENTS.md system prompt."""
    if AGENTS_MD_PATH.exists():
        return AGENTS_MD_PATH.read_text(encoding="utf-8")
    logger.warning(f"AGENTS.md not found at {AGENTS_MD_PATH}")
    return "You are Jarvis, an AI assistant for macOS. Use tools to accomplish tasks."


def _load_skills_content() -> str:
    """Load all skill files and return as a single string for the system prompt.
    
    Skills are inlined here (not passed to create_deep_agent) to prevent
    the skills directory path from appearing in the agent's local context.
    """
    if not SKILLS_DIR.exists():
        return ""
    
    skill_texts = []
    for skill_path in sorted(SKILLS_DIR.glob("*.skill.md")):
        try:
            content = skill_path.read_text(encoding="utf-8").strip()
            if content:
                skill_texts.append(content)
        except Exception as e:
            logger.warning(f"Failed to load skill {skill_path.name}: {e}")
    
    if not skill_texts:
        return ""
    
    return "\n---\n\n## Skills Reference\n\n" + "\n\n".join(skill_texts)


def build_system_prompt(directory: Optional[str] = None) -> str:
    """Build the system prompt: directory context (FIRST) + AGENTS.md + skills.

    Working directory is placed at the very top so the model sees it before
    anything else. Skills are inlined (not passed to create_deep_agent).
    """
    parts = []

    # Working directory FIRST — this is the most important context
    if directory:
        parts.append(
            f"## WORKING DIRECTORY (CRITICAL)\n\n"
            f"Your working directory is: `{directory}`\n\n"
            f"ALL file operations (`ls`, `read_file`, `write_file`, `edit_file`, `glob`, `grep`, `execute`) "
            f"operate relative to this directory. You MUST use this directory. "
            f"Do NOT ask the user which directory to use — you already know it.\n\n"
            f"When the user says \"list files\", \"show files\", or similar → immediately run `ls` on `{directory}`.\n"
            f"When the user references a file → it is relative to `{directory}` unless they give an absolute path."
        )

    # Main behavior instructions
    parts.append(load_agents_md())

    # Inline skills content (no paths leak)
    skills = _load_skills_content()
    if skills:
        parts.append(skills)

    from datetime import datetime, timezone
    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    parts.append(f"\n---\n\nCurrent date/time: {now}")

    return "\n\n".join(parts)


def list_available_skills() -> list[str]:
    """List all available skill names."""
    if not SKILLS_DIR.exists():
        return []
    return [
        p.stem.replace(".skill", "")
        for p in SKILLS_DIR.glob("*.skill.md")
    ]
