"""LangGraph Checkpointing with SQLite."""

import os
import aiosqlite
from langgraph.checkpoint.sqlite.aio import AsyncSqliteSaver

CHECKPOINT_DB_DIR = os.path.expanduser("~/Library/Application Support/JarvisOS")
CHECKPOINT_DB_PATH = os.path.join(CHECKPOINT_DB_DIR, "checkpoints.db")

_checkpointer: AsyncSqliteSaver | None = None
_conn: aiosqlite.Connection | None = None


async def init_checkpointer() -> AsyncSqliteSaver:
    """Initialize the LangGraph SQLite checkpointer."""
    global _checkpointer, _conn
    os.makedirs(CHECKPOINT_DB_DIR, exist_ok=True)
    _conn = await aiosqlite.connect(CHECKPOINT_DB_PATH)
    _checkpointer = AsyncSqliteSaver(_conn)
    await _checkpointer.setup()
    return _checkpointer


async def close_checkpointer():
    """Close the checkpointer connection."""
    global _conn, _checkpointer
    if _conn:
        await _conn.close()
        _conn = None
    _checkpointer = None


def get_checkpointer() -> AsyncSqliteSaver | None:
    """Get the initialized checkpointer (None if not yet initialized)."""
    return _checkpointer
