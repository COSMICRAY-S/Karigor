"""Models for 1-on-1 Seeker-Karigor conversations and messages."""

from django.conf import settings
from django.db import models

from core.models import TimeStampedModel


class Conversation(TimeStampedModel):
    """1-on-1 messaging thread between a Seeker and a Karigor."""

    seeker = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='seeker_conversations',
    )
    karigor = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='karigor_conversations',
    )
    booking_request = models.ForeignKey(
        'bookings.BookingRequest',
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='conversations',
    )
    last_message_text = models.TextField(blank=True, default='')
    last_message_at = models.DateTimeField(null=True, blank=True, db_index=True)

    class Meta:
        db_table = 'conversations'
        ordering = ['-last_message_at', '-created_at']
        constraints = [
            models.UniqueConstraint(
                fields=['seeker', 'karigor'],
                name='uniq_conversation_seeker_karigor',
            ),
            models.CheckConstraint(
                condition=~models.Q(seeker=models.F('karigor')),
                name='chk_conv_distinct_users',
            ),
        ]
        indexes = [
            models.Index(fields=['seeker', '-last_message_at'], name='idx_conv_seeker_last'),
            models.Index(fields=['karigor', '-last_message_at'], name='idx_conv_karigor_last'),
        ]

    def __str__(self) -> str:
        return f'Conversation<{self.seeker_id}<->{self.karigor_id}>'


class Message(TimeStampedModel):
    """Individual message inside a Conversation."""

    conversation = models.ForeignKey(
        Conversation,
        on_delete=models.CASCADE,
        related_name='messages',
    )
    sender = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='sent_messages',
    )
    text = models.TextField()
    is_read = models.BooleanField(default=False, db_index=True)
    read_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        db_table = 'messages'
        ordering = ['created_at']
        indexes = [
            models.Index(fields=['conversation', 'created_at'], name='idx_msg_conv_created'),
            models.Index(fields=['conversation', 'is_read'], name='idx_msg_conv_read'),
        ]

    def __str__(self) -> str:
        return f'Message<{self.id}:conv={self.conversation_id}>'
