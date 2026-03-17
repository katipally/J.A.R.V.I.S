"""SQLAlchemy ORM models for JarvisOS."""

import uuid
from datetime import datetime, timezone
from sqlalchemy import Column, String, DateTime, Boolean, Integer, Text, ForeignKey
from sqlalchemy.orm import relationship
from jarvis.db.engine import Base


def generate_uuid() -> str:
    return str(uuid.uuid4())


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


class Conversation(Base):
    __tablename__ = "conversations"

    id = Column(String, primary_key=True, default=generate_uuid)
    title = Column(String, nullable=True)
    directory = Column(String, nullable=True)  # Working directory for this conversation
    model_provider = Column(String, nullable=True)
    model_name = Column(String, nullable=True)
    is_pinned = Column(Boolean, default=False)
    is_archived = Column(Boolean, default=False)
    created_at = Column(DateTime, default=utc_now)
    updated_at = Column(DateTime, default=utc_now, onupdate=utc_now)

    messages = relationship("Message", back_populates="conversation", cascade="all, delete-orphan", order_by="Message.created_at")


class Message(Base):
    __tablename__ = "messages"

    id = Column(String, primary_key=True, default=generate_uuid)
    conversation_id = Column(String, ForeignKey("conversations.id", ondelete="CASCADE"), nullable=False)
    role = Column(String, nullable=False)  # user, assistant, system, tool
    content = Column(Text, nullable=True)
    thinking_content = Column(Text, nullable=True)
    tool_calls_json = Column(Text, nullable=True)  # JSON array of tool calls
    tool_results_json = Column(Text, nullable=True)  # JSON array of tool results
    timeline_items_json = Column(Text, nullable=True)  # JSON array of TimelineItem data
    parent_message_id = Column(String, nullable=True)
    sibling_index = Column(Integer, nullable=False, default=0)
    siblings_count = Column(Integer, nullable=False, default=1)
    token_count = Column(Integer, nullable=True)
    response_time_ms = Column(Integer, nullable=True)
    model = Column(String, nullable=True)
    created_at = Column(DateTime, default=utc_now)

    conversation = relationship("Conversation", back_populates="messages")


class Settings(Base):
    __tablename__ = "settings"

    key = Column(String, primary_key=True)
    value = Column(Text, nullable=False, default="")
    category = Column(String, nullable=False, default="general")
    updated_at = Column(DateTime, default=utc_now, onupdate=utc_now)
