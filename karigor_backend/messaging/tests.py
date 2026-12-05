"""Tests for 1-on-1 messaging conversations, participant isolation, and read state."""

from rest_framework import status
from rest_framework.test import APITestCase

from notifications.models import Notification


class MessagingAPITests(APITestCase):
    def setUp(self):
        self.seeker = self.client.post(
            '/api/auth/register',
            {
                'name': 'Seeker A',
                'phone': '01611111111',
                'email': 'sa@example.com',
                'password': 'pass123',
                'role': 'seeker',
            },
            format='json',
        ).data
        self.karigor = self.client.post(
            '/api/auth/register',
            {
                'name': 'Karigor B',
                'phone': '01622222222',
                'email': 'kb@example.com',
                'password': 'pass123',
                'role': 'karigor',
            },
            format='json',
        ).data
        self.outsider = self.client.post(
            '/api/auth/register',
            {
                'name': 'Outsider C',
                'phone': '01633333333',
                'email': 'oc@example.com',
                'password': 'pass123',
                'role': 'seeker',
            },
            format='json',
        ).data

    def test_conversation_messaging_notifications_and_isolation(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        conv = self.client.post(
            '/api/conversations/start/',
            {'karigor_id': self.karigor['user']['id']},
            format='json',
        )
        self.assertEqual(conv.status_code, status.HTTP_201_CREATED)
        conv_id = conv.data['id']

        msg = self.client.post(
            f'/api/conversations/{conv_id}/messages/',
            {'text': 'আপনি কখন আসতে পারবেন?'},
            format='json',
        )
        self.assertEqual(msg.status_code, status.HTTP_201_CREATED)
        self.assertTrue(
            Notification.objects.filter(
                user_id=self.karigor['user']['id'], notification_type='message'
            ).exists()
        )

        # Outsider cannot read conversation messages
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.outsider["access"]}')
        self.assertEqual(
            self.client.get(f'/api/conversations/{conv_id}/messages/').status_code,
            status.HTTP_404_NOT_FOUND,
        )

        # Karigor marks messages read
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.karigor["access"]}')
        mark = self.client.post(f'/api/conversations/{conv_id}/mark-read/', {}, format='json')
        self.assertEqual(mark.status_code, status.HTTP_200_OK)
        self.assertEqual(mark.data['marked_read'], 1)
