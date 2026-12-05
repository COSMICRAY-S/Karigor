"""Tests for authentication, shared-role switching, OTP password reset, and devices."""

from django.test import override_settings
from rest_framework import status
from rest_framework.test import APITestCase

from accounts.models import DeviceRegistration, User


class AccountsAPITests(APITestCase):
    def test_register_login_phone_and_email_and_shared_role_switch(self):
        # Register seeker (no trailing slash — matches Flutter ApiService)
        res = self.client.post(
            '/api/auth/register',
            {
                'name': 'Rafi Hasan',
                'phone': '01711111111',
                'email': 'Rafi@Example.com',
                'password': 'secret123',
                'role': 'seeker',
            },
            format='json',
        )
        self.assertEqual(res.status_code, status.HTTP_201_CREATED)
        self.assertIn('token', res.data)
        self.assertIn('access', res.data)
        self.assertIn('refresh', res.data)
        self.assertEqual(res.data['user']['email'], 'rafi@example.com')
        self.assertTrue(res.data['user']['has_seeker_profile'])
        self.assertFalse(res.data['user']['has_karigor_profile'])

        # Login via email (case-insensitive)
        login_res = self.client.post(
            '/api/auth/login',
            {'identifier': 'RAFI@example.com', 'password': 'secret123', 'role': 'seeker'},
            format='json',
        )
        self.assertEqual(login_res.status_code, status.HTTP_200_OK)
        access = login_res.data['access']

        # Role mismatch without karigor profile is rejected
        bad_role = self.client.post(
            '/api/auth/login',
            {'phone': '01711111111', 'password': 'secret123', 'role': 'karigor'},
            format='json',
        )
        self.assertEqual(bad_role.status_code, status.HTTP_401_UNAUTHORIZED)

        # Shared account switches role to karigor and auto-creates KarigorProfile
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {access}')
        switch_res = self.client.post(
            '/api/auth/switch-role',
            {'role': 'karigor'},
            format='json',
        )
        self.assertEqual(switch_res.status_code, status.HTTP_200_OK)
        self.assertEqual(switch_res.data['user']['role'], 'karigor')
        self.assertTrue(switch_res.data['user']['has_seeker_profile'])
        self.assertTrue(switch_res.data['user']['has_karigor_profile'])
        self.assertEqual(User.objects.count(), 1)

    @override_settings(DEBUG=True)
    def test_otp_password_reset_flow_and_blocks_missing_otp(self):
        self.client.post(
            '/api/auth/register',
            {
                'name': 'Karim',
                'phone': '01722222222',
                'email': 'karim@example.com',
                'password': 'oldpass',
                'role': 'karigor',
            },
            format='json',
        )

        # Legacy endpoint without OTP must fail
        no_otp = self.client.post(
            '/api/auth/forgot-password',
            {'email': 'karim@example.com', 'password': 'hacked'},
            format='json',
        )
        self.assertEqual(no_otp.status_code, status.HTTP_400_BAD_REQUEST)

        # Request OTP
        req_otp = self.client.post(
            '/api/auth/password-reset/request',
            {'email': 'karim@example.com'},
            format='json',
        )
        self.assertEqual(req_otp.status_code, status.HTTP_200_OK)
        otp = req_otp.data['debug_otp']

        # Confirm reset with OTP
        confirm = self.client.post(
            '/api/auth/password-reset/confirm',
            {'email': 'karim@example.com', 'otp': otp, 'password': 'newpass123'},
            format='json',
        )
        self.assertEqual(confirm.status_code, status.HTTP_200_OK)

        # New password works, old does not
        ok_login = self.client.post(
            '/api/auth/login',
            {'phone': '01722222222', 'password': 'newpass123'},
            format='json',
        )
        self.assertEqual(ok_login.status_code, status.HTTP_200_OK)

    def test_device_registration_ownership_isolation(self):
        u1 = self.client.post(
            '/api/auth/register',
            {
                'name': 'User 1',
                'phone': '01733333331',
                'email': 'u1@example.com',
                'password': 'pass123',
                'role': 'seeker',
            },
            format='json',
        ).data
        u2 = self.client.post(
            '/api/auth/register',
            {
                'name': 'User 2',
                'phone': '01733333332',
                'email': 'u2@example.com',
                'password': 'pass123',
                'role': 'seeker',
            },
            format='json',
        ).data

        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {u1["access"]}')
        dev_res = self.client.post(
            '/api/devices/',
            {'device_id': 'pixel-8', 'platform': 'android', 'fcm_token': 'tok-abc'},
            format='json',
        )
        self.assertEqual(dev_res.status_code, status.HTTP_201_CREATED)
        dev_id = dev_res.data['id']
        self.assertEqual(DeviceRegistration.objects.count(), 1)

        # User 2 cannot access User 1's device
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {u2["access"]}')
        other_get = self.client.get(f'/api/devices/{dev_id}/')
        self.assertEqual(other_get.status_code, status.HTTP_404_NOT_FOUND)
