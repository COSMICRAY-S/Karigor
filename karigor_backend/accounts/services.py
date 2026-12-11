"""Authentication, OTP email verification, new-device trust, and role-switching services."""

import secrets
from datetime import timedelta

from django.conf import settings
from django.contrib.auth.hashers import check_password, make_password
from django.core.mail import send_mail
from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from rest_framework.exceptions import APIException, AuthenticationFailed, Throttled, ValidationError
from rest_framework_simplejwt.tokens import RefreshToken

from profiles.services import ProfileService

from .models import DeviceRegistration, EmailOTP, PasswordResetOTP, User


class EmailDeliveryUnavailable(APIException):
    status_code = 503
    default_detail = (
        'OTP email delivery is not configured. Set EMAIL_HOST_USER and '
        'EMAIL_HOST_PASSWORD to a Gmail account and App Password.'
    )
    default_code = 'email_delivery_unavailable'


class AuthService:
    """Reusable authentication, OTP, device-trust, and account management operations."""

    @staticmethod
    def _ensure_email_delivery_configured() -> None:
        backend = getattr(settings, 'EMAIL_BACKEND', '')
        if 'console' in backend.lower():
            raise EmailDeliveryUnavailable()

    @staticmethod
    def issue_tokens_for_user(user: User) -> dict:
        refresh = RefreshToken.for_user(user)
        refresh['role'] = user.role
        access_token = str(refresh.access_token)
        return {
            'token': access_token,
            'access': access_token,
            'refresh': str(refresh),
        }

    @staticmethod
    def _send_otp_email(user: User, purpose: str, raw_otp: str) -> None:
        expiry_mins = getattr(settings, 'OTP_EXPIRY_MINUTES', 10)
        subjects = {
            EmailOTP.PURPOSE_EMAIL_VERIFICATION: 'Karigor Khoj — Verify your email address',
            EmailOTP.PURPOSE_NEW_DEVICE: 'Karigor Khoj — New device login verification',
            EmailOTP.PURPOSE_PASSWORD_RESET: 'Karigor Khoj — Password reset verification code',
        }
        messages = {
            EmailOTP.PURPOSE_EMAIL_VERIFICATION: (
                f'Hello {user.name},\n\n'
                f'Your Karigor Khoj email verification OTP is: {raw_otp}\n'
                f'This code expires in {expiry_mins} minutes.\n'
            ),
            EmailOTP.PURPOSE_NEW_DEVICE: (
                f'Hello {user.name},\n\n'
                f'A login was attempted from a new or untrusted device.\n'
                f'Your verification OTP is: {raw_otp}\n'
                f'This code expires in {expiry_mins} minutes. If this was not you, reset your password immediately.\n'
            ),
            EmailOTP.PURPOSE_PASSWORD_RESET: (
                f'Hello {user.name},\n\n'
                f'Your Karigor Khoj password reset OTP is: {raw_otp}\n'
                f'This code expires in {expiry_mins} minutes.\n'
            ),
        }
        send_mail(
            subject=subjects.get(purpose, 'Karigor Khoj Verification Code'),
            message=messages.get(purpose, f'Your OTP code is: {raw_otp}'),
            from_email=getattr(settings, 'DEFAULT_FROM_EMAIL', 'noreply@karigorkhoj.local'),
            recipient_list=[user.email],
            fail_silently=False,
        )

    @classmethod
    @transaction.atomic
    def issue_email_otp(cls, user: User, purpose: str, *, is_resend: bool = False) -> str:
        cls._ensure_email_delivery_configured()
        now = timezone.now()
        cooldown = getattr(settings, 'OTP_RESEND_COOLDOWN_SECONDS', 30)
        max_resends = getattr(settings, 'OTP_MAX_RESENDS_PER_WINDOW', 5)
        expiry_mins = getattr(settings, 'OTP_EXPIRY_MINUTES', 10)

        latest = (
            EmailOTP.objects.select_for_update()
            .filter(user=user, purpose=purpose, used_at__isnull=True)
            .order_by('-created_at')
            .first()
        )
        new_resend_count = 0
        if latest is not None and is_resend:
            elapsed = (now - latest.last_sent_at).total_seconds()
            if elapsed < cooldown:
                wait_sec = max(1, int(cooldown - elapsed))
                raise Throttled(
                    wait=wait_sec,
                    detail=f'অনুগ্রহ করে {wait_sec} সেকেন্ড পর আবার OTP পাঠান।',
                )
            if latest.resend_count >= max_resends and (now - latest.created_at) < timedelta(minutes=15):
                raise Throttled(
                    detail='অনেকবার OTP পাঠানো হয়েছে। অনুগ্রহ করে কিছুক্ষণ পর চেষ্টা করুন।',
                )
            new_resend_count = latest.resend_count + 1

        EmailOTP.objects.filter(user=user, purpose=purpose, used_at__isnull=True).update(
            used_at=now
        )

        raw_otp = f'{secrets.randbelow(1000000):06d}'
        EmailOTP.objects.create(
            user=user,
            purpose=purpose,
            otp_hash=make_password(raw_otp),
            expires_at=now + timedelta(minutes=expiry_mins),
            resend_count=new_resend_count,
            last_sent_at=now,
        )
        cls._send_otp_email(user, purpose, raw_otp)
        return raw_otp

    @staticmethod
    def _record_failed_attempt(model_cls, record_pk: int) -> None:
        from django.db.models import F

        with transaction.atomic():
            model_cls.objects.filter(pk=record_pk).update(attempts=F('attempts') + 1)

    @classmethod
    def verify_email_otp(cls, user: User, purpose: str, otp: str) -> None:
        with transaction.atomic():
            record = (
                EmailOTP.objects.select_for_update()
                .filter(user=user, purpose=purpose, used_at__isnull=True)
                .order_by('-created_at')
                .first()
            )
            if record is None or not record.is_valid():
                raise ValidationError({'otp': 'OTP মেয়াদ উত্তীর্ণ বা অকার্যকর'})

            if check_password(otp.strip(), record.otp_hash):
                record.used_at = timezone.now()
                record.save(update_fields=['used_at', 'updated_at'])
                return

        # Persist failed attempt outside the failing transaction so lockout survives ValidationError
        cls._record_failed_attempt(EmailOTP, record.pk)
        raise ValidationError({'otp': 'সঠিক OTP কোড দিন'})

    @classmethod
    @transaction.atomic
    def register_user(
        cls,
        *,
        name: str,
        email: str,
        password: str,
        role: str,
        phone: str | None = None,
        preferred_language: str = 'en',
        device_id: str | None = None,
        device_name: str = '',
        platform: str = 'android',
    ) -> tuple[User, dict | str]:
        require_verification = getattr(settings, 'AUTH_REQUIRE_VERIFICATION', True)
        if require_verification:
            cls._ensure_email_delivery_configured()
        normalized_email = email.strip().lower()
        trimmed_phone = phone.strip() if phone and phone.strip() else None

        existing = User.objects.filter(email__iexact=normalized_email).first()
        if existing is not None:
            raise ValidationError({'email': 'এই ইমেইলে আগেই অ্যাকাউন্ট আছে'})
        if trimmed_phone and User.objects.filter(phone=trimmed_phone).exists():
            raise ValidationError({'phone': 'এই নম্বরে আগেই অ্যাকাউন্ট আছে'})

        user = User.objects.create_user(
            email=normalized_email,
            name=name.strip(),
            password=password,
            role=role,
            phone=trimmed_phone,
            preferred_language=preferred_language,
            is_active=not require_verification,
            is_email_verified=not require_verification,
        )

        if not require_verification:
            user.email_verified_at = timezone.now()
            user.save(update_fields=['email_verified_at', 'updated_at'])
            ProfileService.ensure_profile_for_role(user, role)

        if device_id and device_id.strip():
            DeviceRegistration.objects.get_or_create(
                user=user,
                device_id=device_id.strip(),
                defaults={
                    'device_name': device_name.strip(),
                    'platform': platform,
                    'is_trusted': not require_verification,
                    'is_active': True,
                },
            )

        if not require_verification:
            if device_id and device_id.strip():
                cls.trust_device(
                    user=user,
                    device_id=device_id.strip(),
                    device_name=device_name,
                    platform=platform,
                )
            return user, cls.issue_tokens_for_user(user)

        raw_otp = cls.issue_email_otp(user, EmailOTP.PURPOSE_EMAIL_VERIFICATION)
        return user, raw_otp

    @classmethod
    def verify_registration_email(
        cls,
        *,
        email: str,
        otp: str,
        device_id: str | None = None,
        device_name: str = '',
        platform: str = 'android',
    ) -> tuple[User, dict]:
        normalized_email = email.strip().lower()
        user = User.objects.filter(email__iexact=normalized_email).first()
        if user is None:
            raise ValidationError({'email': 'এই ইমেইলটি নিবন্ধিত নয়'})

        cls.verify_email_otp(user, EmailOTP.PURPOSE_EMAIL_VERIFICATION, otp)

        with transaction.atomic():
            user = User.objects.select_for_update().get(pk=user.pk)
            now = timezone.now()
            user.is_active = True
            user.is_email_verified = True
            user.email_verified_at = now
            user.save(update_fields=['is_active', 'is_email_verified', 'email_verified_at', 'updated_at'])

            ProfileService.ensure_profile_for_role(user, user.role)

            if device_id and device_id.strip():
                cls.trust_device(
                    user=user,
                    device_id=device_id.strip(),
                    device_name=device_name,
                    platform=platform,
                )

            tokens = cls.issue_tokens_for_user(user)
            return user, tokens

    @classmethod
    @transaction.atomic
    def trust_device(
        cls,
        *,
        user: User,
        device_id: str,
        device_name: str = '',
        platform: str = 'android',
        fcm_token: str = '',
        app_version: str = '',
    ) -> DeviceRegistration:
        now = timezone.now()
        trust_days = getattr(settings, 'DEVICE_TRUST_DAYS', 30)
        defaults = {
            'platform': platform,
            'is_trusted': True,
            'trusted_at': now,
            'trust_expires_at': now + timedelta(days=trust_days),
            'is_active': True,
        }
        if device_name:
            defaults['device_name'] = device_name.strip()
        if fcm_token:
            defaults['fcm_token'] = fcm_token.strip()
        if app_version:
            defaults['app_version'] = app_version.strip()

        device, _ = DeviceRegistration.objects.update_or_create(
            user=user,
            device_id=device_id.strip(),
            defaults=defaults,
        )
        return device

    @classmethod
    def authenticate_user(
        cls,
        *,
        identifier: str,
        password: str,
        role: str | None = None,
        device_id: str | None = None,
        device_name: str = '',
        platform: str = 'android',
    ) -> dict:
        ident = identifier.strip()
        user = User.objects.filter(Q(email__iexact=ident) | Q(phone=ident)).first()

        if user is None or not user.check_password(password):
            raise AuthenticationFailed('ইমেইল বা পাসওয়ার্ড ভুল')

        require_verification = getattr(settings, 'AUTH_REQUIRE_VERIFICATION', True)
        if not require_verification:
            if not user.is_email_verified or not user.is_active:
                user.is_active = True
                user.is_email_verified = True
                user.email_verified_at = timezone.now()
                user.save(update_fields=[
                    'is_active',
                    'is_email_verified',
                    'email_verified_at',
                    'updated_at',
                ])
            ProfileService.ensure_profile_for_role(user, user.role)
        elif not user.is_email_verified or not user.is_active:
            cls.issue_email_otp(user, EmailOTP.PURPOSE_EMAIL_VERIFICATION)
            return {
                'requires_email_verification': True,
                'email': user.email,
                'message': 'অ্যাকাউন্ট সক্রিয় করতে ইমেইল OTP যাচাই করুন',
            }

        if role:
            if role not in (User.ROLE_SEEKER, User.ROLE_KARIGOR):
                raise ValidationError({'role': 'Invalid role specified.'})
            has_role_profile = (
                user.has_seeker_profile if role == User.ROLE_SEEKER else user.has_karigor_profile
            )
            if user.role != role and not has_role_profile:
                raise AuthenticationFailed('নির্বাচিত ভূমিকায় এই অ্যাকাউন্টটি নিবন্ধিত নয়')
            if user.role != role and has_role_profile:
                user.role = role
                user.save(update_fields=['role', 'updated_at'])

        # Device trust challenges apply only when the verification policy is enabled.
        clean_device_id = (device_id or '').strip()
        device = (
            DeviceRegistration.objects.filter(user=user, device_id=clean_device_id).first()
            if clean_device_id
            else None
        )
        if require_verification and (
            not clean_device_id or device is None or not device.is_currently_trusted()
        ):
            if clean_device_id:
                DeviceRegistration.objects.update_or_create(
                    user=user,
                    device_id=clean_device_id,
                    defaults={
                        'device_name': device_name.strip(),
                        'platform': platform,
                        'is_active': True,
                    },
                )
            cls.issue_email_otp(user, EmailOTP.PURPOSE_NEW_DEVICE)
            return {
                'requires_device_verification': True,
                'email': user.email,
                'device_id': clean_device_id,
                'message': 'নতুন ডিভাইস শনাক্ত হয়েছে। ইমেইলে পাঠানো OTP দিন।',
            }

        # Update device metadata when a device ID is available, then issue tokens.
        if not require_verification and clean_device_id:
            device = cls.trust_device(
                user=user,
                device_id=clean_device_id,
                device_name=device_name,
                platform=platform,
            )
        if device is not None:
            device.last_seen_at = timezone.now()
            if device_name:
                device.device_name = device_name.strip()
            device.save(update_fields=['last_seen_at', 'device_name', 'updated_at'])

        tokens = cls.issue_tokens_for_user(user)
        return {
            'user': user,
            'device_trusted': True,
            **tokens,
        }

    @classmethod
    def verify_new_device_login(
        cls,
        *,
        email: str,
        otp: str,
        device_id: str,
        device_name: str = '',
        platform: str = 'android',
    ) -> tuple[User, dict]:
        normalized_email = email.strip().lower()
        user = User.objects.filter(email__iexact=normalized_email).first()
        if user is None:
            raise ValidationError({'email': 'এই ইমেইলটি নিবন্ধিত নয়'})

        if not user.is_email_verified or not user.is_active:
            raise AuthenticationFailed('অ্যাকাউন্টটি এখনও যাচাই করা হয়নি')

        cls.verify_email_otp(user, EmailOTP.PURPOSE_NEW_DEVICE, otp)

        with transaction.atomic():
            user = User.objects.select_for_update().get(pk=user.pk)
            cls.trust_device(
                user=user,
                device_id=device_id,
                device_name=device_name,
                platform=platform,
            )
            tokens = cls.issue_tokens_for_user(user)
            return user, tokens

    @classmethod
    @transaction.atomic
    def switch_active_role(cls, user: User, target_role: str, create_if_missing: bool = True) -> tuple[User, dict]:
        if target_role not in (User.ROLE_SEEKER, User.ROLE_KARIGOR):
            raise ValidationError({'role': 'Role must be seeker or karigor.'})

        if create_if_missing:
            ProfileService.ensure_profile_for_role(user, target_role)
        else:
            has_profile = (
                user.has_seeker_profile if target_role == User.ROLE_SEEKER else user.has_karigor_profile
            )
            if not has_profile:
                raise ValidationError({'role': f'User does not have a {target_role} profile yet.'})

        if user.role != target_role:
            user.role = target_role
            user.save(update_fields=['role', 'updated_at'])

        tokens = cls.issue_tokens_for_user(user)
        return user, tokens

    @classmethod
    @transaction.atomic
    def create_password_reset_otp(cls, email: str) -> tuple[User, str]:
        normalized_email = email.strip().lower()
        user = User.objects.filter(email__iexact=normalized_email).first()
        if user is None:
            raise ValidationError({'email': 'এই ইমেইলটি নিবন্ধিত নয়'})

        raw_otp = cls.issue_email_otp(user, EmailOTP.PURPOSE_PASSWORD_RESET)
        return user, raw_otp

    @classmethod
    def confirm_password_reset(cls, email: str, otp: str, new_password: str) -> None:
        normalized_email = email.strip().lower()
        user = User.objects.filter(email__iexact=normalized_email).first()
        if user is None:
            raise ValidationError({'email': 'এই ইমেইলটি নিবন্ধিত নয়'})

        # Prefer EmailOTP; keep PasswordResetOTP fallback for any existing records
        if EmailOTP.objects.filter(
            user=user, purpose=EmailOTP.PURPOSE_PASSWORD_RESET, used_at__isnull=True
        ).exists():
            cls.verify_email_otp(user, EmailOTP.PURPOSE_PASSWORD_RESET, otp)
        else:
            wrong_pk = None
            with transaction.atomic():
                otp_record = (
                    PasswordResetOTP.objects.select_for_update()
                    .filter(user=user, used_at__isnull=True)
                    .order_by('-created_at')
                    .first()
                )
                if otp_record is None or not otp_record.is_valid():
                    raise ValidationError({'otp': 'OTP মেয়াদ উত্তীর্ণ বা অকার্যকর'})
                if not check_password(otp.strip(), otp_record.otp_hash):
                    wrong_pk = otp_record.pk
                else:
                    otp_record.used_at = timezone.now()
                    otp_record.save(update_fields=['used_at', 'updated_at'])
            if wrong_pk is not None:
                cls._record_failed_attempt(PasswordResetOTP, wrong_pk)
                raise ValidationError({'otp': 'সঠিক OTP কোড দিন'})

        with transaction.atomic():
            user = User.objects.select_for_update().get(pk=user.pk)
            user.set_password(new_password)
            user.save(update_fields=['password', 'updated_at'])

    @staticmethod
    @transaction.atomic
    def register_device(
        user: User,
        *,
        device_id: str,
        platform: str = 'android',
        device_name: str = '',
        fcm_token: str = '',
        app_version: str = '',
    ) -> DeviceRegistration:
        device, _ = DeviceRegistration.objects.update_or_create(
            user=user,
            device_id=device_id.strip(),
            defaults={
                'platform': platform,
                'device_name': device_name.strip(),
                'fcm_token': fcm_token.strip(),
                'app_version': app_version.strip(),
                'is_active': True,
            },
        )
        return device
