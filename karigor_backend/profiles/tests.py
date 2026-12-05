"""Tests for categories, skills, provider search/geo/pagination, locations, and image uploads."""

import io
import shutil
import tempfile

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from PIL import Image
from rest_framework import status
from rest_framework.test import APITestCase

from profiles.models import ProfileImage, ServiceCategory, Skill, UserLocation


def _make_test_png() -> SimpleUploadedFile:
    buf = io.BytesIO()
    Image.new('RGB', (32, 32), color=(193, 80, 46)).save(buf, format='PNG')
    buf.seek(0)
    return SimpleUploadedFile('avatar.png', buf.read(), content_type='image/png')


class ProfilesAPITests(APITestCase):
    def setUp(self):
        self.k1 = self.client.post(
            '/api/auth/register',
            {
                'name': 'Jasim Plumber',
                'phone': '01811111111',
                'email': 'k1@example.com',
                'password': 'pass123',
                'role': 'karigor',
            },
            format='json',
        ).data
        self.k2 = self.client.post(
            '/api/auth/register',
            {
                'name': 'Kamal Painter',
                'phone': '01822222222',
                'email': 'k2@example.com',
                'password': 'pass123',
                'role': 'karigor',
            },
            format='json',
        ).data

    def test_seeded_categories_and_skills(self):
        cats = self.client.get('/api/categories/')
        self.assertEqual(cats.status_code, status.HTTP_200_OK)
        self.assertGreaterEqual(cats.data['count'], 6)
        self.assertTrue(ServiceCategory.objects.filter(slug='painter').exists())
        self.assertTrue(Skill.objects.exists())

    def test_provider_updates_require_auth_and_ownership(self):
        # Unauthenticated status update blocked
        unauth = self.client.put(
            '/api/providers/status',
            {'provider_id': self.k1['user']['id'], 'is_online': False},
            format='json',
        )
        self.assertEqual(unauth.status_code, status.HTTP_401_UNAUTHORIZED)

        # k2 cannot edit k1's profile
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k2["access"]}')
        forbidden = self.client.put(
            '/api/providers/profile',
            {'provider_id': self.k1['user']['id'], 'bio': 'hacked'},
            format='json',
        )
        self.assertEqual(forbidden.status_code, status.HTTP_403_FORBIDDEN)

        # k2 updates own category using variant spelling 'রঙ মিস্ত্রি' and clears bio to ''
        ok_prof = self.client.put(
            '/api/providers/profile',
            {'provider_id': self.k2['user']['id'], 'service_category': 'রঙ মিস্ত্রি', 'bio': ''},
            format='json',
        )
        self.assertEqual(ok_prof.status_code, status.HTTP_200_OK)
        self.assertEqual(ok_prof.data['profile']['service_category'], 'রং মিস্ত্রি')
        self.assertEqual(ok_prof.data['profile']['bio'], '')

    def test_provider_geo_filter_search_and_pagination(self):
        # Set k1 in Dhaka, k2 far away
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k1["access"]}')
        self.client.put(
            '/api/providers/location',
            {'latitude': 23.8103, 'longitude': 90.4125},
            format='json',
        )
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k2["access"]}')
        self.client.put(
            '/api/providers/location',
            {'latitude': 24.0100, 'longitude': 89.2400},
            format='json',
        )
        self.client.put(
            '/api/providers/profile',
            {'service_category': 'রঙ মিস্ত্রি'},
            format='json',
        )
        self.client.credentials()

        # Geo filter near Dhaka returns only k1
        near = self.client.get('/api/providers?lat=23.8103&lng=90.4125&radius=5')
        self.assertEqual(near.status_code, status.HTTP_200_OK)
        self.assertEqual(len(near.data), 1)
        self.assertEqual(near.data[0]['id'], self.k1['user']['id'])

        # Category filter 'রং' matches k2 ('রং মিস্ত্রি') even if entered as 'রঙ মিস্ত্রি'
        painters = self.client.get('/api/providers?category=রং')
        self.assertEqual(len(painters.data), 1)
        self.assertEqual(painters.data[0]['id'], self.k2['user']['id'])

        # Pagination works when ?page= is passed
        paged = self.client.get('/api/providers?page=1&page_size=1')
        self.assertEqual(paged.status_code, status.HTTP_200_OK)
        self.assertEqual(paged.data['count'], 2)
        self.assertEqual(len(paged.data['results']), 1)

    def test_user_location_single_current_and_profile_image_upload(self):
        tmp_media = tempfile.mkdtemp()
        try:
            with override_settings(MEDIA_ROOT=tmp_media):
                self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k1["access"]}')

                # Multiple location updates keep only one is_current=True
                self.client.post(
                    '/api/locations/',
                    {'latitude': 23.81, 'longitude': 90.41, 'city': 'Dhaka'},
                    format='json',
                )
                self.client.post(
                    '/api/locations/',
                    {'latitude': 23.82, 'longitude': 90.42, 'city': 'Dhaka'},
                    format='json',
                )
                self.assertEqual(
                    UserLocation.objects.filter(user_id=self.k1['user']['id'], is_current=True).count(),
                    1,
                )

                # Upload profile image
                up = self.client.post(
                    '/api/profile-images/',
                    {'profile_type': 'karigor', 'image': _make_test_png(), 'caption': 'Avatar'},
                    format='multipart',
                )
                self.assertEqual(up.status_code, status.HTTP_201_CREATED)
                self.assertTrue(up.data['is_primary'])
                self.assertEqual(ProfileImage.objects.count(), 1)
        finally:
            shutil.rmtree(tmp_media, ignore_errors=True)
