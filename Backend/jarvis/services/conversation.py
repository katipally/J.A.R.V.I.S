"""Conversation CRUD service."""

import uuid
from datetime import datetime, timezone
from typing import Optional
from sqlalchemy import select, update, delete, func
from sqlalchemy.orm import selectinload
from jarvis.db import get_session
from jarvis.db.models import Conversation, Message


class ConversationService:
    """Business logic for conversations."""

    async def create(self, title: Optional[str] = None, directory: Optional[str] = None,
                     model_provider: Optional[str] = None, model_name: Optional[str] = None) -> Conversation:
        async with get_session() as session:
            conv = Conversation(
                id=str(uuid.uuid4()),
                title=title or "New Conversation",
                directory=directory,
                model_provider=model_provider,
                model_name=model_name,
            )
            session.add(conv)
            await session.commit()
            await session.refresh(conv)
            return conv

    async def get(self, conversation_id: str) -> Optional[Conversation]:
        async with get_session() as session:
            result = await session.execute(
                select(Conversation)
                .options(selectinload(Conversation.messages))
                .where(Conversation.id == conversation_id)
            )
            return result.scalar_one_or_none()

    async def list_all(self, limit: int = 50, offset: int = 0) -> list[tuple]:
        """Returns list of (Conversation, message_count) tuples."""
        async with get_session() as session:
            stmt = (
                select(Conversation, func.count(Message.id).label("msg_count"))
                .outerjoin(Message, Message.conversation_id == Conversation.id)
                .group_by(Conversation.id)
                .order_by(Conversation.updated_at.desc())
                .limit(limit)
                .offset(offset)
            )
            result = await session.execute(stmt)
            return list(result.all())

    async def update(self, conversation_id: str, **kwargs) -> Optional[Conversation]:
        async with get_session() as session:
            kwargs["updated_at"] = datetime.now(timezone.utc)
            await session.execute(
                update(Conversation)
                .where(Conversation.id == conversation_id)
                .values(**kwargs)
            )
            await session.commit()
            return await self.get(conversation_id)

    async def update_metadata(self, conversation_id: str,
                               model_provider: Optional[str] = None,
                               model_name: Optional[str] = None,
                               directory: Optional[str] = None) -> None:
        """Update conversation metadata (provider, model, directory) if provided."""
        values = {"updated_at": datetime.now(timezone.utc)}
        if model_provider:
            values["model_provider"] = model_provider
        if model_name:
            values["model_name"] = model_name
        if directory:
            values["directory"] = directory
        async with get_session() as session:
            await session.execute(
                update(Conversation)
                .where(Conversation.id == conversation_id)
                .values(**values)
            )
            await session.commit()

    async def delete(self, conversation_id: str) -> bool:
        async with get_session() as session:
            result = await session.execute(
                delete(Conversation).where(Conversation.id == conversation_id)
            )
            await session.commit()
            return result.rowcount > 0

    async def add_message(self, conversation_id: str, role: str, content: str,
                          thinking_content: Optional[str] = None,
                          tool_calls_json: Optional[str] = None,
                          tool_results_json: Optional[str] = None,
                          timeline_items_json: Optional[str] = None,
                          token_count: Optional[int] = None,
                          response_time_ms: Optional[int] = None,
                          model: Optional[str] = None) -> Message:
        async with get_session() as session:
            msg = Message(
                id=str(uuid.uuid4()),
                conversation_id=conversation_id,
                role=role,
                content=content,
                thinking_content=thinking_content,
                tool_calls_json=tool_calls_json,
                tool_results_json=tool_results_json,
                timeline_items_json=timeline_items_json,
                token_count=token_count,
                response_time_ms=response_time_ms,
                model=model,
            )
            session.add(msg)
            # Update conversation timestamp
            await session.execute(
                update(Conversation)
                .where(Conversation.id == conversation_id)
                .values(updated_at=datetime.now(timezone.utc))
            )
            await session.commit()
            await session.refresh(msg)
            return msg

    async def get_messages(self, conversation_id: str, limit: int = 50, offset: int = 0) -> list[Message]:
        async with get_session() as session:
            result = await session.execute(
                select(Message)
                .where(Message.conversation_id == conversation_id)
                .order_by(Message.created_at.asc())
                .limit(limit)
                .offset(offset)
            )
            return list(result.scalars().all())


conversation_service = ConversationService()
