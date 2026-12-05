"""Notification creation and read-state services."""

from django.utils import timezone

from .models import Notification


class NotificationService:
    """Reusable helper for creating and marking notifications read."""

    @staticmethod
    def create_notification(
        *,
        user,
        title: str,
        body: str,
        notification_type: str = 'system',
        reference_type: str = '',
        reference_id: int | None = None,
    ) -> Notification:
        return Notification.objects.create(
            user=user,
            title=title.strip(),
            body=body.strip(),
            notification_type=notification_type,
            reference_type=reference_type,
            reference_id=reference_id,
        )

    @staticmethod
    def mark_read(notification: Notification) -> Notification:
        if not notification.is_read:
            notification.is_read = True
            notification.read_at = timezone.now()
            notification.save(update_fields=['is_read', 'read_at', 'updated_at'])
        return notification
