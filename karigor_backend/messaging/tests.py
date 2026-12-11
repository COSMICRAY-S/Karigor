"""Tests for Phase 5 persistent 1-on-1 messaging, pagination, unread counts, logout persistence, and WebSockets."""

from asgiref.sync import sync_to_async
from channels.testing import WebsocketCommunicator
from django.test import TransactionTestCase, override_settings
from rest_framework import status
from rest_framework.test import APITestCase

from bookings.models import ServiceRequest
from config.asgi import application as asgi_application
from messaging.models import Conversation, Message
from notifications.models import Notification
from profiles.tests import _register_and_verify


@override_settings(
    DEBUG=True,
    EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend',
    AUTH_REQUIRE_VERIFICATION=True,
)
class MessagingAPITests(APITestCase):
    def setUp(self):
        self.seeker = _register_and_verify(
            self.client, name='Seeker A', email='sa@example.com', role='seeker', device_id='msa'
        )
        self.karigor = _register_and_verify(
            self.client, name='Karigor B', email='kb@example.com', role='karigor', device_id='mkb'
        )
        self.outsider = _register_and_verify(
            self.client, name='Outsider C', email='oc@example.com', role='seeker', device_id='moc'
        )

    def test_conversation_messaging_notifications_and_isolation(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        sr = ServiceRequest.objects.create(
            seeker_id=self.seeker['user']['id'],
            title='Sink pipe repair',
            description='Kitchen sink leaking',
        )

        # Start conversation linked to service request
        conv = self.client.post(
            '/api/conversations/start/',
            {'karigor_id': self.karigor['user']['id'], 'service_request': sr.id},
            format='json',
        )
        self.assertEqual(conv.status_code, status.HTTP_201_CREATED)
        conv_id = conv.data['id']
        self.assertEqual(conv.data['service_request'], sr.id)

        # Starting again with same participants reuses the exact same conversation (no duplicates)
        conv_again = self.client.post(
            '/api/conversations/start/',
            {'karigor_id': self.karigor['user']['id'], 'service_request': sr.id},
            format='json',
        )
        self.assertEqual(conv_again.data['id'], conv_id)
        self.assertEqual(Conversation.objects.count(), 1)

        # Send message with idempotency client_message_id
        msg = self.client.post(
            f'/api/conversations/{conv_id}/messages/',
            {'text': 'আপনি কখন আসতে পারবেন?', 'client_message_id': 'cli-1'},
            format='json',
        )
        self.assertEqual(msg.status_code, status.HTTP_201_CREATED)
        msg_dup = self.client.post(
            f'/api/conversations/{conv_id}/messages/',
            {'text': 'আপনি কখন আসতে পারবেন?', 'client_message_id': 'cli-1'},
            format='json',
        )
        self.assertEqual(msg_dup.status_code, status.HTTP_201_CREATED)
        self.assertEqual(msg_dup.data['id'], msg.data['id'])
        self.assertEqual(Message.objects.filter(conversation_id=conv_id).count(), 1)

        # Empty message rejected
        bad_msg = self.client.post(
            f'/api/conversations/{conv_id}/messages/', {'text': '   '}, format='json'
        )
        self.assertEqual(bad_msg.status_code, status.HTTP_400_BAD_REQUEST)

        self.assertTrue(
            Notification.objects.filter(
                user_id=self.karigor['user']['id'], notification_type='message'
            ).exists()
        )

        # Outsider cannot read or send messages in this conversation
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.outsider["access"]}')
        self.assertEqual(
            self.client.get(f'/api/conversations/{conv_id}/messages/').status_code,
            status.HTTP_404_NOT_FOUND,
        )
        self.assertEqual(
            self.client.post(
                f'/api/conversations/{conv_id}/messages/', {'text': 'Sneak'}, format='json'
            ).status_code,
            status.HTTP_404_NOT_FOUND,
        )

        # Karigor checks unread count and marks read
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.karigor["access"]}')
        unread = self.client.get('/api/conversations/unread-count/')
        self.assertEqual(unread.status_code, status.HTTP_200_OK)
        self.assertEqual(unread.data['unread_count'], 1)

        mark = self.client.post(f'/api/conversations/{conv_id}/mark-read/', {}, format='json')
        self.assertEqual(mark.status_code, status.HTTP_200_OK)
        self.assertEqual(mark.data['marked_read'], 1)

        unread_after = self.client.get('/api/conversations/unread-count/')
        self.assertEqual(unread_after.data['unread_count'], 0)

    def test_message_pagination_polling_and_logout_login_persistence(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        conv = self.client.post(
            '/api/conversations/start/',
            {'karigor_id': self.karigor['user']['id']},
            format='json',
        )
        conv_id = conv.data['id']

        for i in range(5):
            self.client.post(
                f'/api/conversations/{conv_id}/messages/',
                {'text': f'Message #{i + 1}'},
                format='json',
            )

        # Page pagination (newest-first for older message loading)
        page1 = self.client.get(
            f'/api/conversations/{conv_id}/messages/?ordering=-created_at&page=1&page_size=2'
        )
        self.assertEqual(page1.status_code, status.HTTP_200_OK)
        self.assertEqual(page1.data['count'], 5)
        self.assertEqual(len(page1.data['results']), 2)
        self.assertEqual(page1.data['results'][0]['text'], 'Message #5')

        # after_id polling
        first_id = page1.data['results'][-1]['id']
        after = self.client.get(f'/api/conversations/{conv_id}/messages/?after_id={first_id}')
        self.assertEqual(after.status_code, status.HTTP_200_OK)
        self.assertEqual(len(after.data), 1)
        self.assertEqual(after.data[0]['text'], 'Message #5')

        # Logout and login again -> history preserved
        self.client.post(
            '/api/auth/logout', {'refresh': self.seeker['refresh']}, format='json'
        )
        relogin = self.client.post(
            '/api/auth/login',
            {'identifier': 'sa@example.com', 'password': 'pass1234', 'device_id': 'msa'},
            format='json',
        )
        self.assertEqual(relogin.status_code, status.HTTP_200_OK)
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {relogin.data["access"]}')

        convs = self.client.get('/api/conversations/')
        self.assertEqual(convs.data['count'], 1)
        history = self.client.get(f'/api/conversations/{conv_id}/messages/')
        self.assertEqual(history.data['count'], 5)


@override_settings(
    DEBUG=True,
    EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend',
    AUTH_REQUIRE_VERIFICATION=True,
)
class MessagingWebSocketTests(TransactionTestCase):
    async def test_websocket_auth_and_realtime_message_delivery(self):
        from rest_framework.test import APIClient

        def setup_data():
            c = APIClient()
            s = _register_and_verify(c, name='WS Seeker', email='wss@example.com', role='seeker', device_id='dwss')
            k = _register_and_verify(c, name='WS Karigor', email='wsk@example.com', role='karigor', device_id='dwsk')
            o = _register_and_verify(c, name='WS Outsider', email='wso@example.com', role='seeker', device_id='dwso')
            c.credentials(HTTP_AUTHORIZATION=f'Bearer {s["access"]}')
            res = c.post('/api/conversations/start/', {'karigor_id': k['user']['id']}, format='json')
            return s, k, o, res.data['id']

        seeker, karigor, outsider, conv_id = await sync_to_async(setup_data)()

        # Outsider rejected
        bad_comm = WebsocketCommunicator(
            asgi_application, f'/ws/conversations/{conv_id}/?token={outsider["access"]}'
        )
        connected, code = await bad_comm.connect()
        self.assertFalse(connected)
        self.assertEqual(code, 4403)

        # Participant connects and sends real-time message
        comm_s = WebsocketCommunicator(
            asgi_application, f'/ws/conversations/{conv_id}/?token={seeker["access"]}'
        )
        comm_k = WebsocketCommunicator(
            asgi_application, f'/ws/conversations/{conv_id}/?token={karigor["access"]}'
        )
        ok_s, _ = await comm_s.connect()
        ok_k, _ = await comm_k.connect()
        self.assertTrue(ok_s)
        self.assertTrue(ok_k)

        await comm_s.send_json_to({'type': 'send_message', 'text': 'Hello via WS!', 'client_message_id': 'ws-1'})
        ev_k = await comm_k.receive_json_from(timeout=5)
        self.assertEqual(ev_k['type'], 'chat_message')
        self.assertEqual(ev_k['message']['text'], 'Hello via WS!')

        ev_s = await comm_s.receive_json_from(timeout=5)
        self.assertEqual(ev_s['type'], 'chat_message')

        await comm_s.disconnect()
        await comm_k.disconnect()

        count = await sync_to_async(Message.objects.filter(conversation_id=conv_id).count)()
        self.assertEqual(count, 1)
