"""Tests for Phase 5 Gemini AI integration, persistent AI history, isolation, and reliability."""

from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import httpx2
from django.test import override_settings
from django.contrib.auth import get_user_model
from google.genai import errors as genai_errors
from rest_framework import status
from rest_framework.test import APITestCase

from ai_assistant.models import AIConversation, AIMessage
from bookings.models import ServiceRequest
from profiles.models import KarigorProfile, ServiceCategory
from profiles.tests import _register_and_verify


def _mock_genai_client(reply_text: str = 'I can help with that gas leak. Please shut off the valve first.'):
    client = MagicMock()
    client.models.generate_content.return_value = SimpleNamespace(text=reply_text)
    return client


@override_settings(
    DEBUG=True,
    EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend',
    AUTH_REQUIRE_VERIFICATION=True,
)
class AIAssistantAPITests(APITestCase):
    def setUp(self):
        self.seeker = _register_and_verify(
            self.client, name='Seeker AI', email='ai@example.com', role='seeker', device_id='sai'
        )
        self.other = _register_and_verify(
            self.client, name='Other User', email='otherai@example.com', role='seeker', device_id='oai'
        )
        self.karigor = _register_and_verify(
            self.client, name='Gas Expert', email='gas@example.com', role='karigor', device_id='kai'
        )
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.karigor["access"]}')
        self.client.put(
            '/api/providers/profile',
            {'service_category': 'গ্যাস লাইন'},
            format='json',
        )

    @override_settings(GEMINI_API_KEY='')
    def test_missing_gemini_api_key_returns_clear_error_without_fake_response(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        res = self.client.post(
            '/api/ai/assist',
            {'prompt': 'gas line problem'},
            format='json',
        )
        self.assertEqual(res.status_code, status.HTTP_503_SERVICE_UNAVAILABLE)
        self.assertEqual(res.data['error_code'], 'gemini_not_configured')
        self.assertEqual(AIMessage.objects.count(), 0)

        st = self.client.get('/api/ai/status/')
        self.assertEqual(st.status_code, status.HTTP_200_OK)
        self.assertFalse(st.data['configured'])

    @override_settings(GEMINI_API_KEY='test-gemini-key')
    @patch('ai_assistant.services.genai.Client')
    def test_karigor_ai_search_returns_matching_open_requests_in_profile_area(
        self, mock_client_cls
    ):
        self.client.patch(
            '/api/profiles/karigor/me',
            {
                'service_category': 'Gas Line',
                'division': 'Dhaka',
                'district': 'Dhaka',
                'upazila': 'Mirpur',
                'service_radius_km': '10',
            },
            format='json',
        )
        seeker = get_user_model().objects.get(pk=self.seeker['user']['id'])
        gas = ServiceCategory.objects.get(slug='gas')
        matching = ServiceRequest.objects.create(
            seeker=seeker,
            category=gas,
            title='Repair a gas line',
            description='There is a leak near the kitchen stove.',
            division='Dhaka',
            district='Dhaka',
            upazila='Mirpur',
            area='Mirpur 10',
            budget_amount='1200.00',
        )
        ServiceRequest.objects.create(
            seeker=seeker,
            category=gas,
            title='Gas work in another district',
            description='A gas line needs repair.',
            division='Chattogram',
            district='Chattogram',
            upazila='Kotwali',
        )
        ServiceRequest.objects.create(
            seeker=seeker,
            category=gas,
            title='Closed gas request',
            description='This request is already completed.',
            division='Dhaka',
            district='Dhaka',
            upazila='Mirpur',
            status='completed',
        )

        mock_client_cls.return_value = _mock_genai_client(
            'I found a nearby gas line request in your service area.'
        )
        response = self.client.post(
            '/api/ai/karigor-assist/',
            {'content': 'Find gas line service requests near me', 'language': 'en'},
            format='json',
        )

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(
            [item['id'] for item in response.data['matched_service_requests']],
            [matching.id],
        )
        self.assertEqual(
            response.data['assistant_message']['content'],
            'I found a nearby gas line request in your service area.',
        )
        self.assertEqual(
            response.data['assistant_message']['matched_service_request_ids'],
            [matching.id],
        )
        self.assertEqual(
            response.data['assistant_message']['matched_service_requests'][0]['id'],
            matching.id,
        )
        saved_messages = self.client.get(
            f'/api/ai/conversations/{response.data["conversation_id"]}/messages/'
        )
        saved_assistant = next(
            message for message in saved_messages.data['results']
            if message['sender_type'] == 'assistant'
        )
        self.assertEqual(saved_assistant['matched_service_requests'][0]['id'], matching.id)
        system_instruction = mock_client_cls.return_value.models.generate_content.call_args.kwargs[
            'config'
        ].system_instruction
        self.assertIn('Mirpur', system_instruction)
        self.assertIn('Repair a gas line', system_instruction)
        self.assertNotIn('Seeker AI', system_instruction)

        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        forbidden = self.client.post(
            '/api/ai/karigor-assist/',
            {'content': 'Find gas line requests'},
            format='json',
        )
        self.assertEqual(forbidden.status_code, status.HTTP_403_FORBIDDEN)

    @override_settings(GEMINI_API_KEY='test-gemini-key')
    @patch('ai_assistant.services.genai.Client')
    def test_karigor_ai_search_respects_saved_gps_service_radius(self, mock_client_cls):
        profile = KarigorProfile.objects.get(user_id=self.karigor['user']['id'])
        profile.latitude = 23.81
        profile.longitude = 90.36
        profile.service_radius_km = '5.00'
        profile.save(update_fields=['latitude', 'longitude', 'service_radius_km'])

        seeker = get_user_model().objects.get(pk=self.seeker['user']['id'])
        gas = ServiceCategory.objects.get(slug='gas')
        nearby = ServiceRequest.objects.create(
            seeker=seeker,
            category=gas,
            title='Nearby gas repair',
            description='Repair a gas line nearby.',
            latitude=23.81,
            longitude=90.37,
        )
        ServiceRequest.objects.create(
            seeker=seeker,
            category=gas,
            title='Gas repair outside service radius',
            description='Repair a gas line outside the service area.',
            latitude=23.81,
            longitude=90.50,
        )
        mock_client_cls.return_value = _mock_genai_client('One nearby request matches.')

        response = self.client.post(
            '/api/ai/karigor-assist/',
            {'content': 'Find nearby gas leak repair requests', 'language': 'en'},
            format='json',
        )

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        matches = response.data['matched_service_requests']
        self.assertEqual([item['id'] for item in matches], [nearby.id])
        self.assertGreater(matches[0]['distance'], 0)

    @override_settings(GEMINI_API_KEY='test-gemini-key', GEMINI_MODEL='gemini-3.5-flash-lite')
    @patch('ai_assistant.services.genai.Client')
    def test_gemini_conversation_persistence_continuation_archive_delete_and_isolation(self, mock_client_cls):
        mock_client = _mock_genai_client('আপনার গ্যাস লাইন সমস্যার জন্য প্রথমে চুলা ও মেইন ভালভ বন্ধ করুন।')
        mock_client_cls.return_value = mock_client

        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')

        # Create explicit AI conversation
        conv_res = self.client.post(
            '/api/ai/conversations/',
            {'title': 'Gas Issue Help', 'language': 'bn'},
            format='json',
        )
        self.assertEqual(conv_res.status_code, status.HTTP_201_CREATED)
        conv_id = conv_res.data['id']

        # Turn 1
        res1 = self.client.post(
            f'/api/ai/conversations/{conv_id}/messages/',
            {'content': 'gas line e problem hocche, budget 800 tk'},
            format='json',
        )
        self.assertEqual(res1.status_code, status.HTTP_201_CREATED)
        self.assertEqual(res1.data['assistant_message']['detected_category_slug'], 'gas')
        self.assertEqual(res1.data['assistant_message']['extracted_budget'], '800.00')
        self.assertEqual(res1.data['assistant_message']['model_used'], 'gemini-3.5-flash-lite')
        self.assertEqual(len(res1.data['matched_providers']), 1)
        self.assertEqual(res1.data['matched_providers'][0]['id'], self.karigor['user']['id'])
        self.assertEqual(AIMessage.objects.filter(conversation_id=conv_id).count(), 2)
        generation_config = mock_client.models.generate_content.call_args.kwargs['config']
        self.assertEqual(generation_config.max_output_tokens, 180)
        self.assertIn('2 short sentences and under 45 words', generation_config.system_instruction)
        self.assertIn('plain text only', generation_config.system_instruction)

        # Turn 2: continuing conversation passes prior turns to Gemini
        mock_client.models.generate_content.return_value = SimpleNamespace(
            text='অনুরোধে ঠিকানা ও গন্ধের ধরন লিখে পোস্ট করুন।'
        )
        res2 = self.client.post(
            '/api/ai/assist',
            {'conversation_id': conv_id, 'prompt': 'How should I write my service request?'},
            format='json',
        )
        self.assertEqual(res2.status_code, status.HTTP_201_CREATED)
        self.assertEqual(AIMessage.objects.filter(conversation_id=conv_id).count(), 4)
        _, call_kwargs = mock_client.models.generate_content.call_args
        # 2 prior turns + 1 current turn = 3 Content entries
        self.assertEqual(len(call_kwargs['contents']), 3)

        # Other user cannot read, send, archive, or delete this AI conversation
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.other["access"]}')
        self.assertEqual(
            self.client.get(f'/api/ai/conversations/{conv_id}/messages/').status_code,
            status.HTTP_404_NOT_FOUND,
        )
        self.assertEqual(
            self.client.delete(f'/api/ai/conversations/{conv_id}/').status_code,
            status.HTTP_404_NOT_FOUND,
        )

        # Logout and login -> AI conversations & messages still intact
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        self.client.post('/api/auth/logout', {'refresh': self.seeker['refresh']}, format='json')
        relogin = self.client.post(
            '/api/auth/login',
            {'identifier': 'ai@example.com', 'password': 'pass1234', 'device_id': 'sai'},
            format='json',
        )
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {relogin.data["access"]}')

        listed = self.client.get('/api/ai/conversations/')
        self.assertEqual(listed.data['count'], 1)
        msgs = self.client.get(f'/api/ai/conversations/{conv_id}/messages/')
        self.assertEqual(msgs.data['count'], 4)

        # Archive & unarchive & delete
        arch = self.client.post(f'/api/ai/conversations/{conv_id}/archive/', {}, format='json')
        self.assertTrue(arch.data['is_archived'])
        unarch = self.client.post(f'/api/ai/conversations/{conv_id}/unarchive/', {}, format='json')
        self.assertFalse(unarch.data['is_archived'])

        deleted = self.client.delete(f'/api/ai/conversations/{conv_id}/')
        self.assertEqual(deleted.status_code, status.HTTP_204_NO_CONTENT)
        self.assertFalse(AIConversation.objects.filter(pk=conv_id).exists())

    @override_settings(GEMINI_API_KEY='test-gemini-key', AI_MAX_PROMPT_CHARS=20, AI_RATE_LIMIT_PER_MINUTE=1)
    @patch('ai_assistant.services.genai.Client')
    def test_validation_rate_limiting_and_gemini_failures(self, mock_client_cls):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')

        # Empty prompt -> 400
        self.assertEqual(
            self.client.post('/api/ai/assist', {'prompt': '   '}, format='json').status_code,
            status.HTTP_400_BAD_REQUEST,
        )
        # Too long -> 400
        self.assertEqual(
            self.client.post('/api/ai/assist', {'prompt': 'x' * 25}, format='json').status_code,
            status.HTTP_400_BAD_REQUEST,
        )

        # A provider deadline failure is retried once and does not save a user message.
        client = MagicMock()
        client.models.generate_content.side_effect = genai_errors.ServerError(
            504, {'message': 'deadline exceeded'}, None
        )
        mock_client_cls.return_value = client
        err_res = self.client.post('/api/ai/assist', {'prompt': 'Need plumber'}, format='json')
        self.assertEqual(err_res.status_code, status.HTTP_504_GATEWAY_TIMEOUT)
        self.assertEqual(err_res.data['error_code'], 'gemini_timeout')
        self.assertIn('not saved to chat history', err_res.data['error'])
        self.assertEqual(client.models.generate_content.call_count, 2)
        self.assertEqual(AIMessage.objects.count(), 0)

        # Quota errors are surfaced without making a retry request.
        client.models.generate_content.reset_mock()
        client.models.generate_content.side_effect = genai_errors.ClientError(
            429, {'message': 'quota exceeded'}, None
        )
        quota_res = self.client.post('/api/ai/assist', {'prompt': 'Need plumber'}, format='json')
        self.assertEqual(quota_res.status_code, status.HTTP_429_TOO_MANY_REQUESTS)
        self.assertEqual(quota_res.data['error_code'], 'gemini_quota_exceeded')
        self.assertEqual(client.models.generate_content.call_count, 1)

        # Rate limit check after 1 successful request
        client.models.generate_content.side_effect = None
        client.models.generate_content.return_value = SimpleNamespace(text='Turn off water valve.')
        ok_res = self.client.post('/api/ai/assist', {'prompt': 'Water leak'}, format='json')
        self.assertEqual(ok_res.status_code, status.HTTP_201_CREATED)

        throttled = self.client.post('/api/ai/assist', {'prompt': 'Again'}, format='json')
        self.assertEqual(throttled.status_code, status.HTTP_429_TOO_MANY_REQUESTS)

    @override_settings(
        GEMINI_API_KEY='test-gemini-key',
        GEMINI_MODEL='gemini-3.5-flash-lite',
        GEMINI_TIMEOUT_MS=12000,
    )
    @patch('ai_assistant.services.time.sleep')
    @patch('ai_assistant.services.genai.Client')
    def test_network_read_timeout_retries_once_and_saves_successful_reply(
        self, mock_client_cls, mock_sleep
    ):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        client = _mock_genai_client('Turn off the water valve and contact a plumber.')
        client.models.generate_content.side_effect = [
            httpx2.ReadTimeout('read timed out'),
            SimpleNamespace(text='Turn off the water valve and contact a plumber.'),
        ]
        mock_client_cls.return_value = client

        res = self.client.post('/api/ai/assist', {'prompt': 'Water leak'}, format='json')

        self.assertEqual(res.status_code, status.HTTP_201_CREATED)
        self.assertEqual(client.models.generate_content.call_count, 2)
        mock_sleep.assert_called_once_with(0.5)
        self.assertEqual(AIMessage.objects.filter(sender_type='assistant').count(), 1)
        self.assertEqual(
            res.data['assistant_message']['content'],
            'Turn off the water valve and contact a plumber.',
        )
        http_options = mock_client_cls.call_args.kwargs['http_options']
        self.assertEqual(http_options.timeout, 12000)
        self.assertEqual(http_options.retry_options.attempts, 1)
