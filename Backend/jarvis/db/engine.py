"""SQLite async database engine with WAL mode."""

import os
from sqlalchemy.ext.asyncio import create_async_engine, AsyncSession, async_sessionmaker
from sqlalchemy.orm import DeclarativeBase
from sqlalchemy import event

DB_DIR = os.path.expanduser("~/Library/Application Support/JarvisOS")
DB_PATH = os.path.join(DB_DIR, "jarvis.db")
DB_URL = f"sqlite+aiosqlite:///{DB_PATH}"


class Base(DeclarativeBase):
    pass


engine = create_async_engine(DB_URL, echo=False)
async_session = async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)


async def init_db(clear_data: bool = False):
    """Initialize database: create directory, tables, and enable WAL mode.
    
    Args:
        clear_data: If True, drop all conversation/message data for a fresh start.
    """
    os.makedirs(DB_DIR, exist_ok=True)

    from jarvis.db.models import Conversation, Message, Settings  # noqa: F401

    async with engine.begin() as conn:
        # Enable WAL mode for better concurrent access
        await conn.execute(
            __import__("sqlalchemy").text("PRAGMA journal_mode=WAL")
        )
        await conn.execute(
            __import__("sqlalchemy").text("PRAGMA foreign_keys=ON")
        )
        await conn.run_sync(Base.metadata.create_all)

        # Migrations: add columns that may be missing from old schema
        _text = __import__("sqlalchemy").text
        migrations = [
            "ALTER TABLE conversations ADD COLUMN directory TEXT",
            "ALTER TABLE messages ADD COLUMN tool_calls_json TEXT",
            "ALTER TABLE messages ADD COLUMN tool_results_json TEXT",
            "ALTER TABLE messages ADD COLUMN timeline_items_json TEXT",
            "ALTER TABLE messages ADD COLUMN thinking_content TEXT",
            "ALTER TABLE messages ADD COLUMN token_count INTEGER",
            "ALTER TABLE messages ADD COLUMN response_time_ms INTEGER",
            "ALTER TABLE messages ADD COLUMN model TEXT",
            "ALTER TABLE settings ADD COLUMN updated_at DATETIME",
        ]
        for sql in migrations:
            try:
                await conn.execute(_text(sql))
            except Exception:
                pass  # Column already exists

        if clear_data:
            await conn.execute(_text("DELETE FROM messages"))
            await conn.execute(_text("DELETE FROM conversations"))


async def close_db():
    """Dispose of the database engine."""
    await engine.dispose()


def get_session() -> AsyncSession:
    """Get a new async session."""
    return async_session()
