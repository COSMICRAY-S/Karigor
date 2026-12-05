"""Tests for AI assistant conversations, intent/budget parsing, and live provider matching."""

from rest_framework import status
from rest_framework.test import APITestCase

from ai_assistant.models import AIMessage


class AIAssistantAPITests(APITestCase):
    def setUp(self):
        self.seeker = self.client.post(
            '/api/auth/register',
            {
                'name': 'Seeker AI',
                'phone': '01511111111',
                'email': 'ai@example.com',
                'password': 'pass123',
                'role': 'seeker',
            },
            format='json',
        ).data
        self.karigor = self.client.post(
            '/api/auth/register',
            {
                'name': 'Gas Expert',
                'phone': '01522222222',
                'email': 'gas@example.com',
                'password': 'pass123',
                'role': 'karigor',
            },
            format='json',
        ).data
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
