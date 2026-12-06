"""Transactional messaging service with participant verification and WebSocket broadcast."""

import logging

from asgiref.sync import async_to_sync
from channels.layers import get_channel_layer
from django.db import IntegrityError, transaction
from django.db.models import Q
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User
from notifications.services import NotificationService

from .models import Conversation, Message
from .serializers import MessageSerializer

logger = logging.getLogger(__name__)
MAX_MESSAGE_CHARS = 4000


def _broadcast_event(group_name: str, event: dict) -> None:
    try:
        layer = get_channel_layer()
        if layer is not None:
            async_to_sync(layer.group_send)(group_name, event)
    except Exception as exc:
        logger.debug('WebSocket broadcast skipped for %s: %s', group_name, exc)


class MessagingService:
    """Reusable operations for 1-on-1 conversations and messages."""

    @staticmethod
    @transaction.atomic
    def get_or_create_conversation(
        *,
        seeker: User,
        karigor: User,
        booking_request=None,
        service_request=None,
        booking=None,
    ) -> Conversation:
        if seeker.id == karigor.id:
            raise ValidationError({'participant': 'নিজের সাথে চ্যাট করা যাবে না'})

        if booking is not None:
            if service_request is None and booking.service_request_id:
                service_request = booking.service_request
            if booking_request is None and booking.booking_request_id:
                booking_request = booking.booking_request

        conv, created = Conversation.objects.get_or_create(
            seeker=seeker,
            karigor=karigor,
            defaults={
                'booking_request': booking_request,
                'service_request': service_request,
                'booking': booking,
            },
        )
        if not created:
            update_fields = []
            if booking_request is not None and conv.booking_request_id is None:
                conv.booking_request = booking_request
                update_fields.append('booking_request')
            if service_request is not None and conv.service_request_id is None:
                conv.service_request = service_request
                update_fields.append('service_request')
            if booking is not None and conv.booking_id is None:
                conv.booking = booking
                update_fields.append('booking')
            if update_fields:
                conv.save(update_fields=update_fields + ['updated_at'])
        return conv

    @staticmethod
    def assert_participant(conversation: Conversation, user: User) -> None:
        if user.id not in (conversation.seeker_id, conversation.karigor_id) and not user.is_staff:
            raise PermissionDenied('এই কথোপকথনে প্রবেশের অনুমতি আপনার নেই')

    @classmethod
    @transaction.atomic
    def send_message(
        cls,
        *,
        conversation: Conversation,
        sender: User,
        text: str,
        client_message_id: str = '',
        broadcast: bool = True,
    ) -> Message:
        conv = Conversation.objects.select_for_update().get(pk=conversation.pk)
        cls.assert_participant(conv, sender)

        cleaned = text.strip()
        if not cleaned:
            raise ValidationError({'text': 'মেসেজ খালি রাখা যাবে না'})
        if len(cleaned) > MAX_MESSAGE_CHARS:
            raise ValidationError({'text': f'Message must be at most {MAX_MESSAGE_CHARS} characters.'})

        client_id = (client_message_id or '').strip()[:64]
        if client_id:
            existing = Message.objects.filter(
                conversation=conv, sender=sender, client_message_id=client_id
            ).first()
            if existing is not None:
                return existing

        try:
            with transaction.atomic():
                msg = Message.objects.create(
                    conversation=conv,
                    sender=sender,
                    text=cleaned,
                    client_message_id=client_id,
                )
        except IntegrityError:
            if client_id:
                existing = Message.objects.filter(
                    conversation=conv, sender=sender, client_message_id=client_id
                ).first()
                if existing is not None:
                    return existing
            raise

        conv.last_message_text = cleaned[:500]
        conv.last_message_at = msg.created_at
        conv.save(update_fields=['last_message_text', 'last_message_at', 'updated_at'])

        recipient = conv.karigor if sender.id == conv.seeker_id else conv.seeker
        NotificationService.create_notification(
            user=recipient,
            title=f'{sender.name} মেসেজ পাঠিয়েছেন',
            body=cleaned[:120],
            notification_type='message',
            reference_type='conversation',
            reference_id=conv.id,
        )

        if broadcast:
            payload = MessageSerializer(msg).data
            transaction.on_commit(
                lambda: (
                    _broadcast_event(
                        f'chat_{conv.id}',
                        {'type': 'chat_message', 'message': payload},
                    ),
                    _broadcast_event(
                        f'inbox_{recipient.id}',
                        {'type': 'inbox_update', 'conversation_id': conv.id, 'message': payload},
                    ),
                    _broadcast_event(
                        f'inbox_{sender.id}',
                        {'type': 'inbox_update', 'conversation_id': conv.id, 'message': payload},
                    ),
                )
            )
        return msg

    @classmethod
    @transaction.atomic
    def mark_read(
        cls, *, conversation: Conversation, reader: User, broadcast: bool = True
    ) -> int:
        cls.assert_participant(conversation, reader)
        now = timezone.now()
        updated = (
            Message.objects.filter(conversation=conversation, is_read=False)
            .exclude(sender=reader)
            .update(is_read=True, read_at=now)
        )
        if updated and broadcast:
            transaction.on_commit(
                lambda: _broadcast_event(
                    f'chat_{conversation.id}',
                    {
                        'type': 'read_receipt',
                        'conversation_id': conversation.id,
                        'reader_id': reader.id,
                        'read_at': now.isoformat(),
                    },
                )
            )
        return updated

    @staticmethod
    def total_unread_count(*, user: User) -> int:
        return (
            Message.objects.filter(
                Q(conversation__seeker=user) | Q(conversation__karigor=user),
                is_read=False,
            )
            .exclude(sender=user)
            .count()
        )
