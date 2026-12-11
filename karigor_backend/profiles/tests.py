"""Tests for Phase 3 Seeker/Karigor profiles, skills, locations, image uploads, and providers."""

import io
import re
import shutil
import tempfile
from unittest.mock import patch

from django.core import mail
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
    if reg.status_code != status.HTTP_201_CREATED:
        raise AssertionError(f'Registration failed: {reg.data}')
    if 'debug_otp' in reg.data:
        raise AssertionError('The registration response must not expose the OTP.')
    match = re.search(r'OTP is: (\d{6})', mail.outbox[-1].body)
    if match is None:
        raise AssertionError('The registration email does not contain a six-digit OTP.')
    ver = client.post(
        '/api/auth/verify-email',
        {
            'email': email,
            'otp': match.group(1),
            'device_id': device_id,
        },
        format='json',
    )
    return ver.data


@override_settings(
    DEBUG=True,
    EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend',
    AUTH_REQUIRE_VERIFICATION=True,
)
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

    def test_bangladesh_administrative_location_validation_and_tree(self):
        tree = self.client.get('/api/locations/administrative/')
        self.assertEqual(tree.status_code, status.HTTP_200_OK)
        self.assertEqual(len(tree.data['divisions']), 8)
        total_districts = sum(len(d['districts']) for d in tree.data['divisions'])
        self.assertEqual(total_districts, 64)

        sylhet = self.client.get('/api/locations/administrative/?district=Sylhet')
        self.assertEqual(sylhet.status_code, status.HTTP_200_OK)
        self.assertIn('Sylhet Sadar', sylhet.data['upazilas'])

        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.s1["access"]}')
        # Mismatched division & district rejected
        bad_div = self.client.post(
            '/api/locations/',
            {'division': 'Dhaka', 'district': 'Sylhet', 'upazila': 'Sylhet Sadar'},
            format='json',
        )
        self.assertEqual(bad_div.status_code, status.HTTP_400_BAD_REQUEST)

        # Invalid upazila under Dhaka rejected
        bad_up = self.client.post(
            '/api/locations/',
            {'division': 'Dhaka', 'district': 'Dhaka', 'upazila': 'NonExistentUpazila'},
            format='json',
        )
        self.assertEqual(bad_up.status_code, status.HTTP_400_BAD_REQUEST)

        # Manual save without GPS coordinates works cleanly
        ok = self.client.post(
            '/api/locations/',
            {
                'division': 'Dhaka',
                'district': 'Dhaka',
                'upazila': 'Mirpur',
                'area': 'Mirpur 10',
                'role_context': 'seeker',
            },
            format='json',
        )
        self.assertEqual(ok.status_code, status.HTTP_201_CREATED)
        self.assertIsNone(ok.data['latitude'])
        self.assertFalse(ok.data['is_gps_enabled'])
        self.assertEqual(ok.data['location_source'], 'manual')

    def test_location_ownership_privacy_and_clear_gps(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k1["access"]}')
        created = self.client.post(
            '/api/locations/',
            {
                'division': 'Chattogram',
                'district': 'Chattogram',
                'upazila': 'Halishahar',
                'area': 'Block G',
                'address': 'Secret House 99',
                'latitude': 22.3569,
                'longitude': 91.7832,
                'role_context': 'karigor',
            },
            format='json',
        )
        self.assertEqual(created.status_code, status.HTTP_201_CREATED)
        loc_id = created.data['id']

        # Another user cannot view or modify k1's UserLocation
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k2["access"]}')
        other_get = self.client.get(f'/api/locations/{loc_id}/')
        self.assertEqual(other_get.status_code, status.HTTP_404_NOT_FOUND)

        # Public provider detail hides exact home address & coordinates
        self.client.credentials()
        pub = self.client.get(f'/api/providers/{self.k1["user"]["id"]}')
        self.assertEqual(pub.status_code, status.HTTP_200_OK)
        self.assertEqual(pub.data['division'], 'Chattogram')
        self.assertEqual(pub.data['district'], 'Chattogram')
        self.assertEqual(pub.data['upazila'], 'Halishahar')
        self.assertNotIn('latitude', pub.data)
        self.assertNotIn('longitude', pub.data)
        self.assertNotIn('address_line', pub.data)
        self.assertIsNone(pub.data['distance'])

        # Clear GPS keeps administrative location
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k1["access"]}')
        cleared = self.client.post('/api/locations/clear-gps/', {}, format='json')
        self.assertEqual(cleared.status_code, status.HTTP_200_OK)
        self.assertIsNone(cleared.data['location']['latitude'])
        self.assertEqual(cleared.data['location']['district'], 'Chattogram')

    def test_reverse_geocode_and_location_filtering_with_and_without_gps(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.s1["access"]}')
        invalid = self.client.post(
            '/api/locations/reverse-geocode/',
            {'latitude': 999, 'longitude': 90.4},
            format='json',
        )
        self.assertEqual(invalid.status_code, status.HTTP_400_BAD_REQUEST)

        # Reverse geocode candidate returns mapped address WITHOUT auto-saving
        before_count = UserLocation.objects.filter(user_id=self.s1['user']['id']).count()
        with patch(
            'profiles.bangladesh_locations.fetch_nominatim_reverse',
            return_value={
                'display_name': 'Mirpur 10, Dhaka, Bangladesh',
                'address': {
                    'state': 'Dhaka Division',
                    'state_district': 'Dhaka District',
                    'city_district': 'Mirpur',
                    'suburb': 'Mirpur 10',
                },
            },
        ):
            res = self.client.post(
                '/api/locations/reverse-geocode/',
                {'latitude': 23.8069, 'longitude': 90.3687},
                format='json',
            )
        self.assertEqual(res.status_code, status.HTTP_200_OK)
        self.assertEqual(res.data['division'], 'Dhaka')
        self.assertEqual(res.data['district'], 'Dhaka')
        self.assertEqual(res.data['upazila'], 'Mirpur')
        self.assertEqual(UserLocation.objects.filter(user_id=self.s1['user']['id']).count(), before_count)

        # Error outside Bangladesh when geocoder unavailable returns 503 cleanly
        with patch('profiles.bangladesh_locations.fetch_nominatim_reverse', side_effect=TimeoutError('timeout')):
            err = self.client.post(
                '/api/locations/reverse-geocode/',
                {'latitude': 10.0, 'longitude': 10.0},
                format='json',
            )
        self.assertEqual(err.status_code, status.HTTP_503_SERVICE_UNAVAILABLE)

        # Filter providers and service requests by division/district/upazila without GPS
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k1["access"]}')
        self.client.post(
            '/api/locations/',
            {'division': 'Sylhet', 'district': 'Sylhet', 'upazila': 'Sylhet Sadar', 'area': 'Zindabazar'},
            format='json',
        )
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k2["access"]}')
        self.client.post(
            '/api/locations/',
            {'division': 'Dhaka', 'district': 'Gazipur', 'upazila': 'Tongi', 'area': 'Station Road'},
            format='json',
        )

        # Create a ServiceRequest with private street address in Sylhet
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.s1["access"]}')
        sr = self.client.post(
            '/api/service-requests/',
            {
                'title': 'Fix ceiling fan',
                'description': 'Fan stopped spinning',
                'division': 'Sylhet',
                'district': 'Sylhet',
                'upazila': 'Sylhet Sadar',
                'area': 'Zindabazar',
                'address': 'Private House 42, Lane 3',
                'latitude': 24.8949,
                'longitude': 91.8687,
                'budget_amount': '600',
            },
            format='json',
        )
        self.assertEqual(sr.status_code, status.HTTP_201_CREATED)
        self.assertEqual(sr.data['address'], 'Private House 42, Lane 3')

        # Non-participant Karigor filtering by district/upazila gets SR without private street address/coords
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.k1["access"]}')
        filtered_sr = self.client.get('/api/service-requests/?district=Sylhet&upazila=Sylhet%20Sadar')
        self.assertEqual(filtered_sr.status_code, status.HTTP_200_OK)
        self.assertEqual(len(filtered_sr.data['results']), 1)
        self.assertEqual(filtered_sr.data['results'][0]['district'], 'Sylhet')
        self.assertEqual(filtered_sr.data['results'][0]['address'], '')
        self.assertIsNone(filtered_sr.data['results'][0]['latitude'])

        # Provider directory administrative filter works without GPS
        self.client.credentials()
        sylhet_karigors = self.client.get('/api/providers?division=Sylhet&district=Sylhet&upazila=Sylhet%20Sadar')
        self.assertEqual(len(sylhet_karigors.data), 1)
        self.assertEqual(sylhet_karigors.data[0]['id'], self.k1['user']['id'])
        self.assertIsNone(sylhet_karigors.data[0]['distance'])

    def test_backend_preferred_language_persistence_across_sessions(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.s1["access"]}')
        upd = self.client.patch('/api/auth/me', {'preferred_language': 'bn'}, format='json')
        self.assertEqual(upd.status_code, status.HTTP_200_OK)
        self.assertEqual(upd.data['preferred_language'], 'bn')
        # User name must remain untouched
        self.assertEqual(upd.data['name'], 'Rafi Seeker')

        me = self.client.get('/api/auth/me')
        self.assertEqual(me.status_code, status.HTTP_200_OK)
        self.assertEqual(me.data['preferred_language'], 'bn')
        self.assertEqual(me.data['name'], 'Rafi Seeker')
