"""WebSocket consumers for real-time 1-on-1 chat and inbox updates."""

import json

from channels.db import database_sync_to_async
from channels.generic.websocket import AsyncWebsocketConsumer
from django.db.models import Q

from .models import Conversation
from .serializers import MessageSerializer
from .services import MessagingService


@database_sync_to_async
def _is_conversation_participant(conversation_id: int, user_id: int) -> bool:
    return Conversation.objects.filter(pk=conversation_id).filter(
        Q(seeker_id=user_id) | Q(karigor_id=user_id)
    ).exists()


@database_sync_to_async
def _save_and_serialize_message(conversation_id: int, user, text: str, client_id: str):
    conv = Conversation.objects.get(pk=conversation_id)
    msg = MessagingService.send_message(
        conversation=conv,
        sender=user,
        text=text,
        client_message_id=client_id,
        broadcast=False,
    )
    return MessageSerializer(msg).data, conv.seeker_id, conv.karigor_id


@database_sync_to_async
def _mark_conversation_read(conversation_id: int, user):
    conv = Conversation.objects.get(pk=conversation_id)
    return MessagingService.mark_read(conversation=conv, reader=user, broadcast=False)


class ChatConsumer(AsyncWebsocketConsumer):
    """Real-time WebSocket endpoint per Conversation (/ws/conversations/<conversation_id>/)."""

    async def connect(self):
        user = self.scope.get('user')
        self.conversation_id = int(self.scope['url_route']['kwargs']['conversation_id'])
        self.group_name = f'chat_{self.conversation_id}'

        if not user or not user.is_authenticated:
            await self.close(code=4401)
            return

        is_participant = await _is_conversation_participant(self.conversation_id, user.id)
        if not is_participant and not getattr(user, 'is_staff', False):
            await self.close(code=4403)
            return

        await self.channel_layer.group_add(self.group_name, self.channel_name)
        await self.accept()

    async def disconnect(self, close_code):
        if hasattr(self, 'group_name'):
            await self.channel_layer.group_discard(self.group_name, self.channel_name)

    async def receive(self, text_data=None, bytes_data=None):
        if not text_data:
            return
        try:
            data = json.loads(text_data)
        except json.JSONDecodeError:
            await self.send(text_data=json.dumps({'type': 'error', 'error': 'Invalid JSON payload.'}))
            return

        action = data.get('type')
        user = self.scope['user']

        if action == 'send_message':
            text = str(data.get('text', ''))
            client_id = str(data.get('client_message_id', ''))
            try:
                payload, seeker_id, karigor_id = await _save_and_serialize_message(
                    self.conversation_id, user, text, client_id
                )
                await self.channel_layer.group_send(
                    self.group_name, {'type': 'chat_message', 'message': payload}
                )
                for uid in (seeker_id, karigor_id):
                    await self.channel_layer.group_send(
                        f'inbox_{uid}',
                        {
                            'type': 'inbox_update',
                            'conversation_id': self.conversation_id,
                            'message': payload,
                        },
                    )
            except Exception as exc:
                await self.send(text_data=json.dumps({'type': 'error', 'error': str(exc)}))
        elif action == 'mark_read':
            updated = await _mark_conversation_read(self.conversation_id, user)
            if updated:
                await self.channel_layer.group_send(
                    self.group_name,
                    {
                        'type': 'read_receipt',
                        'conversation_id': self.conversation_id,
                        'reader_id': user.id,
                        'read_at': '',
                    },
                )

    async def chat_message(self, event):
        await self.send(
            text_data=json.dumps({'type': 'chat_message', 'message': event['message']}, default=str)
        )

    async def read_receipt(self, event):
        await self.send(
            text_data=json.dumps(
                {
                    'type': 'read_receipt',
                    'conversation_id': event['conversation_id'],
                    'reader_id': event['reader_id'],
                    'read_at': event['read_at'],
                }
            )
        )


class InboxConsumer(AsyncWebsocketConsumer):
    """Per-user WebSocket endpoint broadcasting conversation list updates (/ws/inbox/)."""

    async def connect(self):
        user = self.scope.get('user')
        if not user or not user.is_authenticated:
            await self.close(code=4401)
            return
        self.group_name = f'inbox_{user.id}'
        await self.channel_layer.group_add(self.group_name, self.channel_name)
        await self.accept()

    async def disconnect(self, close_code):
        if hasattr(self, 'group_name'):
            await self.channel_layer.group_discard(self.group_name, self.channel_name)

    async def inbox_update(self, event):
        await self.send(
            text_data=json.dumps(
                {
                    'type': 'inbox_update',
                    'conversation_id': event['conversation_id'],
                    'message': event['message'],
                },
                default=str,
            )
        )
