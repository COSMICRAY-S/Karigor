"""Transactional messaging service with participant verification."""

from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User
from notifications.services import NotificationService

from .models import Conversation, Message


class MessagingService:
    """Reusable operations for 1-on-1 conversations and messages."""

    @staticmethod
    @transaction.atomic
    def get_or_create_conversation(*, seeker: User, karigor: User, booking_request=None) -> Conversation:
        if seeker.id == karigor.id:
            raise ValidationError({'participant': 'নিজের সাথে চ্যাট করা যাবে না'})

        conv, created = Conversation.objects.get_or_create(
            seeker=seeker,
            karigor=karigor,
            defaults={'booking_request': booking_request},
        )
        if not created and booking_request is not None and conv.booking_request_id is None:
            conv.booking_request = booking_request
            conv.save(update_fields=['booking_request', 'updated_at'])
        return conv

    @staticmethod
    def assert_participant(conversation: Conversation, user: User) -> None:
        if user.id not in (conversation.seeker_id, conversation.karigor_id) and not user.is_staff:
            raise PermissionDenied('এই কথোপকথনে প্রবেশের অনুমতি আপনার নেই')

    @classmethod
    @transaction.atomic
    def send_message(cls, *, conversation: Conversation, sender: User, text: str) -> Message:
        conv = Conversation.objects.select_for_update().get(pk=conversation.pk)
        cls.assert_participant(conv, sender)

        cleaned = text.strip()
        if not cleaned:
            raise ValidationError({'text': 'মেসেজ খালি রাখা যাবে না'})

        msg = Message.objects.create(
            conversation=conv,
            sender=sender,
            text=cleaned,
        )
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
        return msg

    @classmethod
    @transaction.atomic
    def mark_read(cls, *, conversation: Conversation, reader: User) -> int:
        cls.assert_participant(conversation, reader)
        return (
            Message.objects.filter(conversation=conversation, is_read=False)
            .exclude(sender=reader)
            .update(is_read=True, read_at=timezone.now())
        )
