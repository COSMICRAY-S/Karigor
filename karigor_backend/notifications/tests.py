"""Tests for in-app notifications API."""

from django.test import override_settings
from rest_framework import status
from rest_framework.test import APITestCase

from accounts.models import User
from notifications.services import NotificationService
from profiles.tests import _register_and_verify


@override_settings(
    DEBUG=True,
    EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend',
    AUTH_REQUIRE_VERIFICATION=True,
)
class NotificationsAPITests(APITestCase):
    def test_unread_count_and_mark_all_read(self):
        reg = _register_and_verify(
            self.client, name='Notif User', email='notif@example.com', role='seeker', device_id='dn'
        )
        user = User.objects.get(pk=reg['user']['id'])
        NotificationService.create_notification(user=user, title='N1', body='Body 1')
        NotificationService.create_notification(user=user, title='N2', body='Body 2')

        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {reg["access"]}')
        cnt = self.client.get('/api/notifications/unread-count/')
        self.assertEqual(cnt.status_code, status.HTTP_200_OK)
        self.assertEqual(cnt.data['unread_count'], 2)

        mark_all = self.client.post('/api/notifications/mark-all-read/', {}, format='json')
        self.assertEqual(mark_all.data['marked_read'], 2)
        self.assertEqual(
            self.client.get('/api/notifications/unread-count/').data['unread_count'], 0
        )
