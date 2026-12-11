"""Tests for Phase 3 registration, email OTP, new-device trust, rate limiting, and password reset."""

from datetime import timedelta
import re

from django.core import mail
from django.test import override_settings
from django.utils import timezone
from rest_framework import status
from rest_framework.test import APITestCase
from rest_framework_simplejwt.tokens import RefreshToken

from accounts.models import DeviceRegistration, EmailOTP, User


def _latest_email_otp() -> str:
    match = re.search(r'OTP is: (\d{6})', mail.outbox[-1].body)
    if match is None:
        raise AssertionError('The latest email does not contain a six-digit OTP.')
    return match.group(1)


@override_settings(AUTH_REQUIRE_VERIFICATION=True)
class AccountsAPITests(APITestCase):
    @override_settings(DEBUG=True, EMAIL_BACKEND='django.core.mail.backends.console.EmailBackend')
    def test_registration_requires_email_delivery_instead_of_returning_otp(self):
        response = self.client.post(
            '/api/auth/register',
            {
                'name': 'Email User',
                'email': 'email@example.com',
                'password': 'secret123',
                'confirm_password': 'secret123',
                'role': 'seeker',
            },
            format='json',
        )

        self.assertEqual(response.status_code, status.HTTP_503_SERVICE_UNAVAILABLE)
        self.assertIn('EMAIL_HOST_USER', response.data['detail'])
        self.assertFalse(User.objects.filter(email='email@example.com').exists())

    @override_settings(DEBUG=True, EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend')
    def test_register_email_verification_incorrect_and_expired_otp_and_resend(self):
        # Password mismatch rejected
        bad_pw = self.client.post(
            '/api/auth/register',
            {
                'name': 'Rafi Hasan',
                'email': 'rafi@example.com',
                'password': 'secret123',
                'confirm_password': 'different',
                'role': 'seeker',
            },
            format='json',
        )
        self.assertEqual(bad_pw.status_code, status.HTTP_400_BAD_REQUEST)

        # Register Seeker
        reg = self.client.post(
            '/api/auth/register',
            {
                'name': 'Rafi Hasan',
                'email': 'Rafi@Example.com',
                'password': 'secret123',
                'confirm_password': 'secret123',
                'role': 'seeker',
                'device_id': 'dev-1',
            },
            format='json',
        )
        self.assertEqual(reg.status_code, status.HTTP_201_CREATED)
        self.assertTrue(reg.data['requires_verification'])
        self.assertNotIn('debug_otp', reg.data)
        self.assertEqual(mail.outbox[-1].to, ['rafi@example.com'])
        otp = _latest_email_otp()

        # Duplicate email rejected
        dup = self.client.post(
            '/api/auth/register',
            {
                'name': 'Dup',
                'email': 'rafi@example.com',
                'password': 'secret123',
                'confirm_password': 'secret123',
                'role': 'seeker',
            },
            format='json',
        )
        self.assertEqual(dup.status_code, status.HTTP_400_BAD_REQUEST)

        # Incorrect OTP rejected
        wrong = self.client.post(
            '/api/auth/verify-email',
            {'email': 'rafi@example.com', 'otp': '000000', 'device_id': 'dev-1'},
            format='json',
        )
        self.assertEqual(wrong.status_code, status.HTTP_400_BAD_REQUEST)

        # Resend OTP immediately triggers cooldown rate limit (429)
        too_soon = self.client.post(
            '/api/auth/resend-otp',
            {'email': 'rafi@example.com', 'purpose': 'email_verification'},
            format='json',
        )
        self.assertEqual(too_soon.status_code, status.HTTP_429_TOO_MANY_REQUESTS)

        # Verify expired OTP is rejected
        EmailOTP.objects.filter(user__email='rafi@example.com').update(
            expires_at=timezone.now() - timedelta(minutes=1)
        )
        expired = self.client.post(
            '/api/auth/verify-email',
            {'email': 'rafi@example.com', 'otp': otp, 'device_id': 'dev-1'},
            format='json',
        )
        self.assertEqual(expired.status_code, status.HTTP_400_BAD_REQUEST)

        # Resend after cooldown succeeds and activates account
        with override_settings(OTP_RESEND_COOLDOWN_SECONDS=0):
            resent = self.client.post(
                '/api/auth/resend-otp',
                {'email': 'rafi@example.com', 'purpose': 'email_verification'},
                format='json',
            )
            self.assertEqual(resent.status_code, status.HTTP_200_OK)
            self.assertNotIn('debug_otp', resent.data)
            new_otp = _latest_email_otp()

        ok = self.client.post(
            '/api/auth/verify-email',
            {'email': 'rafi@example.com', 'otp': new_otp, 'device_id': 'dev-1'},
            format='json',
        )
        self.assertEqual(ok.status_code, status.HTTP_200_OK)
        self.assertIn('access', ok.data)
        self.assertTrue(ok.data['user']['is_email_verified'])
        self.assertTrue(ok.data['user']['has_seeker_profile'])

    @override_settings(DEBUG=True, EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend')
    def test_login_trusted_device_new_device_otp_and_logout_restore(self):
        reg = self.client.post(
            '/api/auth/register',
            {
                'name': 'Karigor User',
                'email': 'karigor@example.com',
                'password': 'password123',
                'confirm_password': 'password123',
                'role': 'karigor',
                'device_id': 'trusted-dev',
            },
            format='json',
        )
        self.assertNotIn('debug_otp', reg.data)
        self.client.post(
            '/api/auth/verify-email',
            {'email': 'karigor@example.com', 'otp': _latest_email_otp(), 'device_id': 'trusted-dev'},
            format='json',
        )

        # Login from same trusted device succeeds directly without OTP
        trusted_login = self.client.post(
            '/api/auth/login',
            {'email': 'karigor@example.com', 'password': 'password123', 'device_id': 'trusted-dev'},
            format='json',
        )
        self.assertEqual(trusted_login.status_code, status.HTTP_200_OK)
        self.assertIn('access', trusted_login.data)

        # Logout preserves user data and device trust
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {trusted_login.data["access"]}')
        logout_res = self.client.post(
            '/api/auth/logout',
            {'refresh': trusted_login.data['refresh']},
            format='json',
        )
        self.assertEqual(logout_res.status_code, status.HTTP_200_OK)
        self.client.credentials()

        # Login again on trusted device restores existing account without OTP or duplicate profile
        relogin = self.client.post(
            '/api/auth/login',
            {'email': 'karigor@example.com', 'password': 'password123', 'device_id': 'trusted-dev'},
            format='json',
        )
        self.assertEqual(relogin.status_code, status.HTTP_200_OK)
        self.assertEqual(User.objects.count(), 1)

        # Login from a NEW device requires OTP
        new_dev_login = self.client.post(
            '/api/auth/login',
            {'email': 'karigor@example.com', 'password': 'password123', 'device_id': 'brand-new-phone'},
            format='json',
        )
        self.assertEqual(new_dev_login.status_code, status.HTTP_202_ACCEPTED)
        self.assertTrue(new_dev_login.data['requires_device_verification'])
        self.assertNotIn('debug_otp', new_dev_login.data)

        # Verify new device OTP -> trusts device and issues tokens
        verify_dev = self.client.post(
            '/api/auth/verify-device',
            {
                'email': 'karigor@example.com',
                'otp': _latest_email_otp(),
                'device_id': 'brand-new-phone',
                'device_name': 'Pixel 9',
            },
            format='json',
        )
        self.assertEqual(verify_dev.status_code, status.HTTP_200_OK)
        self.assertIn('access', verify_dev.data)
        self.assertTrue(
            DeviceRegistration.objects.get(
                user__email='karigor@example.com', device_id='brand-new-phone'
            ).is_trusted
        )

        # Expired device trust re-triggers OTP
        DeviceRegistration.objects.filter(device_id='brand-new-phone').update(
            trust_expires_at=timezone.now() - timedelta(days=1)
        )
        expired_trust = self.client.post(
            '/api/auth/login',
            {'email': 'karigor@example.com', 'password': 'password123', 'device_id': 'brand-new-phone'},
            format='json',
        )
        self.assertEqual(expired_trust.status_code, status.HTTP_202_ACCEPTED)
        self.assertTrue(expired_trust.data['requires_device_verification'])

    @override_settings(DEBUG=True, EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend')
    def test_otp_password_reset_flow(self):
        reg = self.client.post(
            '/api/auth/register',
            {
                'name': 'Karim',
                'email': 'karim@example.com',
                'password': 'oldpass123',
                'confirm_password': 'oldpass123',
                'role': 'karigor',
                'device_id': 'dev-k',
            },
            format='json',
        )
        self.assertNotIn('debug_otp', reg.data)
        self.client.post(
            '/api/auth/verify-email',
            {'email': 'karim@example.com', 'otp': _latest_email_otp(), 'device_id': 'dev-k'},
            format='json',
        )

        # Missing OTP rejected
        no_otp = self.client.post(
            '/api/auth/forgot-password',
            {'email': 'karim@example.com', 'password': 'hacked123'},
            format='json',
        )
        self.assertEqual(no_otp.status_code, status.HTTP_400_BAD_REQUEST)

        # Request & confirm reset
        req_otp = self.client.post(
            '/api/auth/password-reset/request',
            {'email': 'karim@example.com'},
            format='json',
        )
        self.assertEqual(req_otp.status_code, status.HTTP_200_OK)
        self.assertNotIn('debug_otp', req_otp.data)

        confirm = self.client.post(
            '/api/auth/password-reset/confirm',
            {
                'email': 'karim@example.com',
                'otp': _latest_email_otp(),
                'password': 'newpass123',
                'confirm_password': 'newpass123',
            },
            format='json',
        )
        self.assertEqual(confirm.status_code, status.HTTP_200_OK)

        ok_login = self.client.post(
            '/api/auth/login',
            {'email': 'karim@example.com', 'password': 'newpass123', 'device_id': 'dev-k'},
            format='json',
        )
        self.assertEqual(ok_login.status_code, status.HTTP_200_OK)

    @override_settings(DEBUG=True, EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend')
    def test_shared_role_switch_and_device_isolation(self):
        r1 = self.client.post(
            '/api/auth/register',
            {
                'name': 'User 1',
                'email': 'u1@example.com',
                'password': 'pass1234',
                'confirm_password': 'pass1234',
                'role': 'seeker',
                'device_id': 'd1',
            },
            format='json',
        )
        u1 = self.client.post(
            '/api/auth/verify-email',
            {'email': 'u1@example.com', 'otp': _latest_email_otp(), 'device_id': 'd1'},
            format='json',
        ).data

        r2 = self.client.post(
            '/api/auth/register',
            {
                'name': 'User 2',
                'email': 'u2@example.com',
                'password': 'pass1234',
                'confirm_password': 'pass1234',
                'role': 'seeker',
                'device_id': 'd2',
            },
            format='json',
        )
        u2 = self.client.post(
            '/api/auth/verify-email',
            {'email': 'u2@example.com', 'otp': _latest_email_otp(), 'device_id': 'd2'},
            format='json',
        ).data

        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {u1["access"]}')
        sw = self.client.post('/api/auth/switch-role', {'role': 'karigor'}, format='json')
        self.assertEqual(sw.status_code, status.HTTP_200_OK)
        self.assertTrue(sw.data['user']['has_seeker_profile'])
        self.assertTrue(sw.data['user']['has_karigor_profile'])

        dev_id = DeviceRegistration.objects.get(user_id=u1['user']['id']).id
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {u2["access"]}')
        self.assertEqual(self.client.get(f'/api/devices/{dev_id}/').status_code, status.HTTP_404_NOT_FOUND)

    @override_settings(DEBUG=True, EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend')
    def test_otp_lockout_persists_after_five_failures_and_me_blocks_role_bypass(self):
        reg = self.client.post(
            '/api/auth/register',
            {
                'name': 'Lockout User',
                'email': 'lock@example.com',
                'phone': '01711112222',
                'password': 'pass1234',
                'confirm_password': 'pass1234',
                'role': 'seeker',
                'device_id': 'lock-dev',
            },
            format='json',
        )
        self.assertEqual(reg.status_code, status.HTTP_201_CREATED)
        self.assertNotIn('debug_otp', reg.data)
        real_otp = _latest_email_otp()

        for _ in range(5):
            bad = self.client.post(
                '/api/auth/verify-email',
                {'email': 'lock@example.com', 'otp': '000000', 'device_id': 'lock-dev'},
                format='json',
            )
            self.assertEqual(bad.status_code, status.HTTP_400_BAD_REQUEST)

        # Even the valid OTP is now locked out because attempts == 5 persisted
        locked = self.client.post(
            '/api/auth/verify-email',
            {'email': 'lock@example.com', 'otp': real_otp, 'device_id': 'lock-dev'},
            format='json',
        )
        self.assertEqual(locked.status_code, status.HTTP_400_BAD_REQUEST)

        # Register second user & verify role cannot be escalated via /api/auth/me
        reg2 = self.client.post(
            '/api/auth/register',
            {
                'name': 'Role Guard User',
                'email': 'rg@example.com',
                'password': 'pass1234',
                'confirm_password': 'pass1234',
                'role': 'seeker',
                'device_id': 'rg-dev',
            },
            format='json',
        )
        v2 = self.client.post(
            '/api/auth/verify-email',
            {'email': 'rg@example.com', 'otp': _latest_email_otp(), 'device_id': 'rg-dev'},
            format='json',
        ).data
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {v2["access"]}')

        patch_role = self.client.patch('/api/auth/me', {'role': 'karigor'}, format='json')
        self.assertEqual(patch_role.status_code, status.HTTP_200_OK)
        self.assertEqual(patch_role.data['role'], 'seeker')

        dup_phone = self.client.patch('/api/auth/me', {'phone': '01711112222'}, format='json')
        self.assertEqual(dup_phone.status_code, status.HTTP_400_BAD_REQUEST)

    def test_health_endpoints_return_ok_without_exposing_secrets(self):
        root = self.client.get('/')
        self.assertEqual(root.status_code, status.HTTP_200_OK)
        self.assertEqual(root.json().get('status'), 'ok')

        health = self.client.get('/api/health/')
        self.assertEqual(health.status_code, status.HTTP_200_OK)
        data = health.json()
        self.assertEqual(data.get('status'), 'ok')
        self.assertEqual(data.get('database'), 'ok')
        body_str = str(data).lower()
        for sensitive in ('secret', 'password', 'gemini', 'database_url'):
            self.assertNotIn(sensitive, body_str)


@override_settings(AUTH_REQUIRE_VERIFICATION=False)
class DirectAuthenticationAPITests(APITestCase):
    def test_registration_login_new_device_logout_and_refresh_need_no_otp(self):
        registration = self.client.post(
            '/api/auth/register',
            {
                'name': 'Demo Seeker',
                'email': 'demo@example.com',
                'password': 'secret123',
                'confirm_password': 'secret123',
                'role': 'seeker',
                'device_id': 'first-device',
            },
            format='json',
        )

        self.assertEqual(registration.status_code, status.HTTP_201_CREATED)
        self.assertFalse(registration.data['requires_verification'])
        self.assertIn('access', registration.data)
        self.assertIn('refresh', registration.data)
        self.assertTrue(registration.data['user']['is_email_verified'])
        user = User.objects.get(email='demo@example.com')
        self.assertTrue(user.check_password('secret123'))
        self.assertTrue(user.has_seeker_profile)
        self.assertEqual(EmailOTP.objects.filter(user=user).count(), 0)

        invalid_login = self.client.post(
            '/api/auth/login',
            {
                'email': 'demo@example.com',
                'password': 'wrong-password',
                'device_id': 'new-device',
            },
            format='json',
        )
        self.assertEqual(invalid_login.status_code, status.HTTP_401_UNAUTHORIZED)

        unknown_email_login = self.client.post(
            '/api/auth/login',
            {
                'email': 'missing@example.com',
                'password': 'secret123',
                'device_id': 'new-device',
            },
            format='json',
        )
        self.assertEqual(
            unknown_email_login.status_code,
            status.HTTP_401_UNAUTHORIZED,
        )

        new_device_login = self.client.post(
            '/api/auth/login',
            {
                'email': 'demo@example.com',
                'password': 'secret123',
                'device_id': 'new-device',
            },
            format='json',
        )
        self.assertEqual(new_device_login.status_code, status.HTTP_200_OK)
        self.assertIn('access', new_device_login.data)
        self.assertTrue(
            DeviceRegistration.objects.get(user=user, device_id='new-device').is_trusted
        )
        self.assertEqual(EmailOTP.objects.filter(user=user).count(), 0)

        refresh_response = self.client.post(
            '/api/auth/refresh',
            {'refresh': new_device_login.data['refresh']},
            format='json',
        )
        self.assertEqual(refresh_response.status_code, status.HTTP_200_OK)
        self.assertIn('access', refresh_response.data)
        self.assertIn('refresh', refresh_response.data)

        self.client.credentials(
            HTTP_AUTHORIZATION=f'Bearer {refresh_response.data["access"]}'
        )
        logout_response = self.client.post(
            '/api/auth/logout',
            {'refresh': refresh_response.data['refresh']},
            format='json',
        )
        self.assertEqual(logout_response.status_code, status.HTTP_200_OK)
        self.client.credentials()

        relogin = self.client.post(
            '/api/auth/login',
            {
                'email': 'demo@example.com',
                'password': 'secret123',
                'device_id': 'another-new-device',
            },
            format='json',
        )
        self.assertEqual(relogin.status_code, status.HTTP_200_OK)
        self.assertEqual(User.objects.count(), 1)

    def test_existing_unverified_account_can_login_and_invalid_password_is_rejected(self):
        user = User.objects.create_user(
            email='legacy@example.com',
            name='Legacy User',
            password='legacy123',
            role='karigor',
            is_active=False,
            is_email_verified=False,
        )

        response = self.client.post(
            '/api/auth/login',
            {
                'email': 'legacy@example.com',
                'password': 'legacy123',
                'device_id': 'fresh-device',
            },
            format='json',
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertIn('access', response.data)
        user.refresh_from_db()
        self.assertTrue(user.is_active)
        self.assertTrue(user.is_email_verified)
        self.assertTrue(user.has_karigor_profile)
        self.assertEqual(EmailOTP.objects.filter(user=user).count(), 0)

        expired_token = RefreshToken.for_user(user)
        expired_token.set_exp(lifetime=timedelta(seconds=-1))
        expired_refresh = self.client.post(
            '/api/auth/refresh',
            {'refresh': str(expired_token)},
            format='json',
        )
        self.assertEqual(expired_refresh.status_code, status.HTTP_401_UNAUTHORIZED)
