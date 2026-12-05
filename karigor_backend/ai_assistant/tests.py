"""Tests for AI assistant conversations, intent/budget parsing, and live provider matching."""

from django.test import override_settings
from rest_framework import status
from rest_framework.test import APITestCase

from ai_assistant.models import AIMessage
from profiles.tests import _register_and_verify


@override_settings(DEBUG=True, EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend')
class AIAssistantAPITests(APITestCase):
    def setUp(self):
        self.seeker = _register_and_verify(
            self.client, name='Seeker AI', email='ai@example.com', role='seeker', device_id='sai'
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

    def test_ai_assist_detects_banglish_intent_budget_and_matches_live_provider(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        res = self.client.post(
            '/api/ai/assist',
            {'prompt': 'gas line e problem hocche, budget 800 tk', 'language': 'bn'},
            format='json',
        )
        self.assertEqual(res.status_code, status.HTTP_201_CREATED)
        self.assertEqual(res.data['assistant_message']['detected_category_slug'], 'gas')
        self.assertEqual(res.data['assistant_message']['extracted_budget'], '800.00')
        self.assertEqual(len(res.data['matched_providers']), 1)
        self.assertEqual(res.data['matched_providers'][0]['id'], self.karigor['user']['id'])
        self.assertEqual(AIMessage.objects.count(), 2)
