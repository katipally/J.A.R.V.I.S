"""Entry point for `python -m jarvis`."""

import uvicorn
from jarvis.config.settings import settings

uvicorn.run(
    "jarvis.main:app",
    host=settings.host,
    port=settings.port,
    log_level="info",
    reload=settings.debug,
)
