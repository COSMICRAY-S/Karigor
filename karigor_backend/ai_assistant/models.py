"""Models for persistent Karigor AI conversations and messages."""

from django.conf import settings
from django.db import models

from core.models import TimeStampedModel


class AIConversation(TimeStampedModel):
    """AI assistant chat session owned by a User."""

    LANG_CHOICES = (
        ('en', 'English'),
        ('bn', 'Bangla'),
    )

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='ai_conversations',
    )
    title = models.CharField(max_length=200, blank=True, default='Karigor AI Chat')
    language = models.CharField(max_length=5, choices=LANG_CHOICES, default='en')
    model_name = models.CharField(max_length=80, blank=True, default='')
    is_archived = models.BooleanField(default=False, db_index=True)
    archived_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        db_table = 'ai_conversations'
        ordering = ['-updated_at']
        indexes = [
            models.Index(fields=['user', 'is_archived', '-updated_at'], name='idx_aiconv_user_arch'),
        ]

    def __str__(self) -> str:
        return f'AIConversation<{self.id}:user={self.user_id}>'


class AIMessage(TimeStampedModel):
    """Individual user prompt or AI assistant response inside an AIConversation."""

    SENDER_CHOICES = (
        ('user', 'User'),
        ('assistant', 'Assistant'),
    )

    conversation = models.ForeignKey(
        AIConversation,
        on_delete=models.CASCADE,
        related_name='messages',
    )
    sender_type = models.CharField(max_length=15, choices=SENDER_CHOICES)
    content = models.TextField()
    detected_category = models.ForeignKey(
        'profiles.ServiceCategory',
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='ai_messages',
    )
    extracted_budget = models.DecimalField(max_digits=10, decimal_places=2, null=True, blank=True)
    safety_tip = models.TextField(blank=True, default='')
    model_used = models.CharField(max_length=80, blank=True, default='')
    suggested_request_title = models.CharField(max_length=200, blank=True, default='')
    suggested_request_description = models.TextField(blank=True, default='')
    recommended_provider_ids = models.JSONField(default=list, blank=True)
    matched_service_request_ids = models.JSONField(default=list, blank=True)

    class Meta:
        db_table = 'ai_messages'
        ordering = ['created_at']
        indexes = [
            models.Index(fields=['conversation', 'created_at'], name='idx_aimsg_conv_created'),
        ]

    def __str__(self) -> str:
        return f'AIMessage<{self.id}:{self.sender_type}>'
