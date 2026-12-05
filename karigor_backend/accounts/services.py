"""Authentication, shared-role switching, and OTP recovery services."""

import secrets
from datetime import timedelta

from django.conf import settings
from django.contrib.auth.hashers import check_password, make_password
from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from rest_framework.exceptions import AuthenticationFailed, ValidationError
from rest_framework_simplejwt.tokens import RefreshToken

from profiles.services import ProfileService

from .models import DeviceRegistration, PasswordResetOTP, User


class AuthService:
    """Reusable authentication and account management operations."""

    @staticmethod
    def issue_tokens_for_user(user: User) -> dict:
        refresh = RefreshToken.for_user(user)
        refresh['role'] = user.role
        access_token = str(refresh.access_token)
        return {
            'token': access_token,  # Legacy Flutter UserModel compatibility
            'access': access_token,
            'refresh': str(refresh),
        }

    @classmethod
    @transaction.atomic
    def register_user(
        cls,
        *,
        name: str,
        phone: str,
        email: str,
        password: str,
        role: str,
        preferred_language: str = 'en',
    ) -> tuple[User, dict]:
        normalized_email = email.strip().lower()
        trimmed_phone = phone.strip()

        if User.objects.filter(phone=trimmed_phone).exists():
            raise ValidationError({'phone': 'এই নম্বরে আগেই অ্যাকাউন্ট আছে'})
        if User.objects.filter(email__iexact=normalized_email).exists():
            raise ValidationError({'email': 'এই ইমেইলে আগেই অ্যাকাউন্ট আছে'})

        user = User.objects.create_user(
            phone=trimmed_phone,
            email=normalized_email,
            name=name.strip(),
            password=password,
            role=role,
            preferred_language=preferred_language,
        )

        ProfileService.ensure_profile_for_role(user, role)
        tokens = cls.issue_tokens_for_user(user)
        return user, tokens

    @classmethod
    def authenticate_user(cls, *, identifier: str, password: str, role: str | None = None) -> tuple[User, dict]:
        ident = identifier.strip()
        user = User.objects.filter(Q(phone=ident) | Q(email__iexact=ident)).first()

        if user is None or not user.check_password(password):
            raise AuthenticationFailed('ফোন নম্বর বা পাসওয়ার্ড ভুল')

        if not user.is_active:
            raise AuthenticationFailed('অ্যাকাউন্টটি নিষ্ক্রিয় করা হয়েছে')

        if role:
            if role not in (User.ROLE_SEEKER, User.ROLE_KARIGOR):
                raise ValidationError({'role': 'Invalid role specified.'})
            has_role_profile = (
                user.has_seeker_profile if role == User.ROLE_SEEKER else user.has_karigor_profile
            )
            if user.role != role and not has_role_profile:
                raise AuthenticationFailed('ফোন নম্বর বা পাসওয়ার্ড ভুল')
            if user.role != role and has_role_profile:
                user.role = role
                user.save(update_fields=['role', 'updated_at'])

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

    @staticmethod
    @transaction.atomic
    def create_password_reset_otp(email: str) -> tuple[User, str]:
        normalized_email = email.strip().lower()
        user = User.objects.filter(email__iexact=normalized_email).first()
        if user is None:
            raise ValidationError({'email': 'এই ইমেইলটি নিবন্ধিত নয়'})

        # Invalidate previous unused OTPs for this user
        PasswordResetOTP.objects.filter(user=user, used_at__isnull=True).update(
            used_at=timezone.now()
        )

        raw_otp = f'{secrets.randbelow(1000000):06d}'
        PasswordResetOTP.objects.create(
            user=user,
            otp_hash=make_password(raw_otp),
            expires_at=timezone.now() + timedelta(minutes=15),
        )
        return user, raw_otp

    @staticmethod
    @transaction.atomic
    def confirm_password_reset(email: str, otp: str, new_password: str) -> None:
        normalized_email = email.strip().lower()
        user = User.objects.select_for_update().filter(email__iexact=normalized_email).first()
        if user is None:
            raise ValidationError({'email': 'এই ইমেইলটি নিবন্ধিত নয়'})

        otp_record = (
            PasswordResetOTP.objects.select_for_update()
            .filter(user=user, used_at__isnull=True)
            .order_by('-created_at')
            .first()
        )
        if otp_record is None or not otp_record.is_valid():
            raise ValidationError({'otp': 'OTP মেয়াদ উত্তীর্ণ বা অকার্যকর'})

        if not check_password(otp.strip(), otp_record.otp_hash):
            otp_record.attempts += 1
            otp_record.save(update_fields=['attempts', 'updated_at'])
            raise ValidationError({'otp': 'সঠিক OTP কোড দিন'})

        user.set_password(new_password)
        user.save(update_fields=['password', 'updated_at'])

        otp_record.used_at = timezone.now()
        otp_record.save(update_fields=['used_at', 'updated_at'])

    @staticmethod
    @transaction.atomic
    def register_device(
        user: User,
        *,
        device_id: str,
        platform: str = 'android',
        fcm_token: str = '',
        app_version: str = '',
    ) -> DeviceRegistration:
        device, _ = DeviceRegistration.objects.update_or_create(
            user=user,
            device_id=device_id.strip(),
            defaults={
                'platform': platform,
                'fcm_token': fcm_token.strip(),
                'app_version': app_version.strip(),
                'is_active': True,
            },
        )
        return device

    @staticmethod
    def should_expose_debug_otp() -> bool:
        return bool(getattr(settings, 'DEBUG', False))
