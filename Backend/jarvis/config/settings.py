"""JarvisOS Backend Configuration — Pydantic Settings (env-driven)."""

from pydantic_settings import BaseSettings
from typing import Optional


class Settings(BaseSettings):
    # Server
    host: str = "127.0.0.1"
    port: int = 8008
    debug: bool = False

    # LLM Provider — no defaults, user must select
    default_provider: Optional[str] = None
    default_model: Optional[str] = None

    # Ollama
    ollama_url: str = "http://localhost:11434"

    # Cloud providers (optional)
    openai_api_key: Optional[str] = None
    anthropic_api_key: Optional[str] = None
    google_api_key: Optional[str] = None
    tavily_api_key: Optional[str] = None

    # DeepAgents features
    memory_enabled: bool = True
    skills_dir: str = "skills"
    memory_dir: str = "~/Library/Application Support/JarvisOS/memory"

    # Context Management
    context_threshold: float = 0.85
    max_tool_calls_per_turn: int = 50
    default_context_length: int = 32768

    # Logging
    log_level: str = "INFO"

    model_config = {
        "env_prefix": "JARVIS_",
        "env_file": ".env",
        "env_file_encoding": "utf-8",
        "extra": "ignore",
    }


settings = Settings()
