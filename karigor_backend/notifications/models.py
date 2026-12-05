"""In-app notification model."""

from django.conf import settings
from django.db import models

from core.models import TimeStampedModel


class Notification(TimeStampedModel):
    """Persistent user notifications triggered by bookings, messages, and system events."""

    TYPE_CHOICES = (
        ('service_request', 'Service Request'),
        ('booking_request', 'Booking Request'),
        ('booking', 'Booking'),
        ('message', 'Message'),
        ('review', 'Review'),
        ('system', 'System'),
    )

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='notifications',
    )
    title = models.CharField(max_length=255)
    body = models.TextField()
    notification_type = models.CharField(
        max_length=40,
        choices=TYPE_CHOICES,
        default='system',
        db_index=True,
    )
    reference_type = models.CharField(max_length=50, blank=True, default='')
    reference_id = models.PositiveIntegerField(null=True, blank=True)
    is_read = models.BooleanField(default=False, db_index=True)
    read_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        db_table = 'notifications'
        ordering = ['-created_at']
        indexes = [
            models.Index(fields=['user', 'is_read', '-created_at'], name='idx_notif_user_read'),
        ]

    def __str__(self) -> str:
        return f'Notification<{self.user_id}:{self.notification_type}>'
