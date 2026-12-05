"""Tests for Phase 3 Seeker/Karigor profiles, skills, locations, image uploads, and providers."""

import io
import shutil
import tempfile

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from PIL import Image
from rest_framework import status
from rest_framework.test import APITestCase

from profiles.models import ProfileImage, ServiceCategory, Skill, UserLocation


def _make_test_png(name: str = 'avatar.png') -> SimpleUploadedFile:
    buf = io.BytesIO()
    Image.new('RGB', (32, 32), color=(193, 80, 46)).save(buf, format='PNG')
    buf.seek(0)
    return SimpleUploadedFile(name, buf.read(), content_type='image/png')


def _register_and_verify(client, *, name: str, email: str, role: str, device_id: str):
    reg = client.post(
        '/api/auth/register',
        {
            'name': name,
            'email': email,
            'password': 'pass1234',
            'confirm_password': 'pass1234',
            'role': role,
            'device_id': device_id,
        },
        format='json',
    )
    ver = client.post(
        '/api/auth/verify-email',
        {'email': email, 'otp': reg.data['debug_otp'], 'device_id': device_id},
        format='json',
    )
    return ver.data


@override_settings(DEBUG=True, EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend')
class ProfilesAPITests(APITestCase):
    def setUp(self):
        self.k1 = _register_and_verify(
            self.client, name='Jasim Plumber', email='k1@example.com', role='karigor', device_id='dk1'
        )
        self.k2 = _register_and_verify(
            self.client, name='Kamal Painter', email='k2@example.com', role='karigor', device_id='dk2'
        )
        self.s1 = _register_and_verify(
            self.client, name='Rafi Seeker', email='s1@example.com', role='seeker', device_id='ds1'
        )

    def test_seeded_categories_and_skills(self):
        cats = self.client.get('/api/categories/')
        self.assertEqual(cats.status_code, status.HTTP_200_OK)
        self.assertGreaterEqual(cats.data['count'], 12)
        self.assertTrue(ServiceCategory.objects.filter(slug='painter').exists())
        self.assertTrue(Skill.objects.exists())

    def test_seeker_and_karigor_profile_updates_and_marketplace_sync(self):
        # Update Seeker profile
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.s1["access"]}')
        s_res = self.client.patch(
            '/api/profiles/seeker/me',
            {
                'name': 'Rafi Updated',
                'phone': '01755555555',
                'address_line': 'House 12, Road 4',
                'city': 'Dhaka',
                'area': 'Mirpur 10',
                'bio': 'Looking for reliable home repairs.',
            },
            format='json',
        )
        self.assertEqual(s_res.status_code, status.HTTP_200_OK)
        self.assertEqual(s_res.data['name'], 'Rafi Updated')
        self.assertEqual(s_res.data['phone'], '01755555555')
        self.assertEqual(s_res.data['area'], 'Mirpur 10')

        # Update Karigor professional profile with skills and charges
        skill_ids = list(Skill.objects.values_list('id', flat=True)[:2])
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k1["access"]}')
        k_res = self.client.patch(
            '/api/profiles/karigor/me',
            {
                'name': 'Master Jasim',
                'phone': '01855555555',
                'professional_title': 'Senior Sanitary & Pipe Engineer',
                'service_category': 'প্লাম্বার',
                'experience_years': 8,
                'hourly_rate': '550.00',
                'bio': '8 years residential & commercial plumbing experience.',
                'address_line': 'Block C, Mirpur',
                'city': 'Dhaka',
                'area': 'Mirpur 10',
                'is_online': True,
                'skill_ids': skill_ids,
            },
            format='json',
        )
        self.assertEqual(k_res.status_code, status.HTTP_200_OK)
        self.assertEqual(k_res.data['name'], 'Master Jasim')
        self.assertEqual(k_res.data['professional_title'], 'Senior Sanitary & Pipe Engineer')
        self.assertEqual(k_res.data['experience_years'], 8)
        self.assertEqual(len(k_res.data['skills_detail']), 2)

        # Verify updated info is visible through public marketplace API (without private PII)
        self.client.credentials()
        pub = self.client.get(f'/api/providers/{self.k1["user"]["id"]}')
        self.assertEqual(pub.status_code, status.HTTP_200_OK)
        self.assertEqual(pub.data['name'], 'Master Jasim')
        self.assertEqual(pub.data['professional_title'], 'Senior Sanitary & Pipe Engineer')
        self.assertEqual(pub.data['hourly_rate'], '550.00')
        self.assertEqual(pub.data['city'], 'Dhaka')
        self.assertEqual(pub.data['area'], 'Mirpur 10')
        self.assertNotIn('email', pub.data)
        self.assertNotIn('phone', pub.data)
        self.assertNotIn('address_line', pub.data)

        # Marketplace search, location filter, and sort
        by_loc = self.client.get('/api/providers?location=Mirpur&sort=experience')
        self.assertEqual(len(by_loc.data), 1)
        self.assertEqual(by_loc.data[0]['id'], self.k1['user']['id'])

        by_title = self.client.get('/api/providers?search=Sanitary')
        self.assertEqual(len(by_title.data), 1)

    def test_provider_updates_require_auth_and_ownership(self):
        unauth = self.client.put(
            '/api/providers/status',
            {'provider_id': self.k1['user']['id'], 'is_online': False},
            format='json',
        )
        self.assertEqual(unauth.status_code, status.HTTP_401_UNAUTHORIZED)

        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k2["access"]}')
        forbidden = self.client.put(
            '/api/providers/profile',
            {'provider_id': self.k1['user']['id'], 'bio': 'hacked'},
            format='json',
        )
        self.assertEqual(forbidden.status_code, status.HTTP_403_FORBIDDEN)

        ok_prof = self.client.put(
            '/api/providers/profile',
            {'provider_id': self.k2['user']['id'], 'service_category': 'রঙ মিস্ত্রি', 'bio': ''},
            format='json',
        )
        self.assertEqual(ok_prof.status_code, status.HTTP_200_OK)
        self.assertEqual(ok_prof.data['profile']['service_category'], 'রং মিস্ত্রি')
        self.assertEqual(ok_prof.data['profile']['bio'], '')

    def test_provider_geo_filter_search_and_pagination(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k1["access"]}')
        self.client.put('/api/providers/location', {'latitude': 23.8103, 'longitude': 90.4125}, format='json')
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k2["access"]}')
        self.client.put('/api/providers/location', {'latitude': 24.0100, 'longitude': 89.2400}, format='json')
        self.client.put('/api/providers/profile', {'service_category': 'রঙ মিস্ত্রি'}, format='json')
        self.client.credentials()

        near = self.client.get('/api/providers?lat=23.8103&lng=90.4125&radius=5')
        self.assertEqual(len(near.data), 1)
        self.assertEqual(near.data[0]['id'], self.k1['user']['id'])

        painters = self.client.get('/api/providers?category=রং')
        self.assertEqual(len(painters.data), 1)

        paged = self.client.get('/api/providers?page=1&page_size=1')
        self.assertEqual(paged.data['count'], 2)
        self.assertEqual(len(paged.data['results']), 1)

    def test_profile_picture_and_portfolio_upload_change_and_remove(self):
        tmp_media = tempfile.mkdtemp()
        try:
            with override_settings(MEDIA_ROOT=tmp_media):
                self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k1["access"]}')

                # Upload avatar
                up1 = self.client.post(
                    '/api/profile-images/',
                    {'profile_type': 'karigor', 'image': _make_test_png('a1.png'), 'is_primary': True},
                    format='multipart',
                )
                self.assertEqual(up1.status_code, status.HTTP_201_CREATED)
                self.assertTrue(up1.data['is_primary'])

                # Upload portfolio image (should not override primary avatar)
                port = self.client.post(
                    '/api/profile-images/',
                    {'profile_type': 'karigor_portfolio', 'image': _make_test_png('work.png'), 'caption': 'Pipe fix'},
                    format='multipart',
                )
                self.assertEqual(port.status_code, status.HTTP_201_CREATED)

                pub = self.client.get(f'/api/providers/{self.k1["user"]["id"]}')
                self.assertIsNotNone(pub.data['avatar_url'])
                self.assertEqual(len(pub.data['portfolio_images']), 1)

                # Remove primary avatar
                rem = self.client.delete('/api/profile-images/remove-primary/?profile_type=karigor')
                self.assertEqual(rem.status_code, status.HTTP_200_OK)
                self.assertEqual(rem.data['removed'], 1)
                self.assertEqual(ProfileImage.objects.filter(profile_type='karigor_portfolio').count(), 1)
        finally:
            shutil.rmtree(tmp_media, ignore_errors=True)
