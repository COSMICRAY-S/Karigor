"""User, device registration, and password reset models."""

from django.contrib.auth.models import AbstractBaseUser, BaseUserManager, PermissionsMixin
from django.db import models
from django.utils import timezone

from core.models import TimeStampedModel


class UserManager(BaseUserManager):
    """Custom manager supporting email-first registration (optional phone) on a shared User model."""

    def create_user(self, email, name='', password=None, role='seeker', phone=None, **extra_fields):
        if not email:
            raise ValueError('Email address is required.')

        normalized_email = self.normalize_email(email).strip().lower()
        normalized_phone = str(phone).strip() if phone and str(phone).strip() else None

        user = self.model(
            phone=normalized_phone,
            email=normalized_email,
            name=(name or '').strip(),
            role=role,
            **extra_fields,
        )
        user.set_password(password)
        user.save(using=self._db)
        return user

    def create_superuser(self, email, name='Admin', password=None, phone=None, **extra_fields):
        extra_fields.setdefault('is_staff', True)
        extra_fields.setdefault('is_superuser', True)
        extra_fields.setdefault('is_active', True)
        extra_fields.setdefault('is_email_verified', True)
        extra_fields.setdefault('role', 'seeker')

        if extra_fields.get('is_staff') is not True:
            raise ValueError('Superuser must have is_staff=True.')
        if extra_fields.get('is_superuser') is not True:
            raise ValueError('Superuser must have is_superuser=True.')

        return self.create_user(
            email=email, name=name, password=password, phone=phone, **extra_fields
        )


class User(AbstractBaseUser, PermissionsMixin):
    """Shared user account supporting both Seeker and Karigor profiles."""

    ROLE_SEEKER = 'seeker'
    ROLE_KARIGOR = 'karigor'
    ROLE_CHOICES = (
        (ROLE_SEEKER, 'Seeker'),
        (ROLE_KARIGOR, 'Karigor'),
    )

    LANG_CHOICES = (
        ('en', 'English'),
        ('bn', 'Bangla'),
    )

    name = models.CharField(max_length=255)
    phone = models.CharField(max_length=50, unique=True, null=True, blank=True, db_index=True)
    email = models.EmailField(max_length=255, unique=True, db_index=True)
    role = models.CharField(max_length=20, choices=ROLE_CHOICES, default=ROLE_SEEKER, db_index=True)
    preferred_language = models.CharField(max_length=5, choices=LANG_CHOICES, default='en')

    is_email_verified = models.BooleanField(default=False, db_index=True)
    email_verified_at = models.DateTimeField(null=True, blank=True)
    is_active = models.BooleanField(default=True)
    is_staff = models.BooleanField(default=False)
    date_joined = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    objects = UserManager()

    USERNAME_FIELD = 'email'
    REQUIRED_FIELDS = ['name']

    class Meta:
        db_table = 'users'
        ordering = ['-date_joined']
        indexes = [
            models.Index(fields=['phone'], name='idx_users_phone'),
            models.Index(fields=['email'], name='idx_users_email'),
            models.Index(fields=['role', 'is_active'], name='idx_users_role_active'),
        ]
        constraints = [
            models.CheckConstraint(
                condition=models.Q(role__in=['seeker', 'karigor']),
                name='chk_users_role_valid',
            ),
        ]

    def __str__(self) -> str:
        return f'{self.name} ({self.phone})'

    @property
    def has_seeker_profile(self) -> bool:
        return hasattr(self, 'seeker_profile')

    @property
    def has_karigor_profile(self) -> bool:
        return hasattr(self, 'karigor_profile')


class DeviceRegistration(TimeStampedModel):
    """Registered client devices and push notification tokens."""

    PLATFORM_CHOICES = (
        ('android', 'Android'),
        ('ios', 'iOS'),
        ('web', 'Web'),
        ('other', 'Other'),
    )

    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name='devices')
    device_id = models.CharField(max_length=255)
    device_name = models.CharField(max_length=120, blank=True, default='')
    platform = models.CharField(max_length=20, choices=PLATFORM_CHOICES, default='android')
    fcm_token = models.TextField(blank=True, default='')
    app_version = models.CharField(max_length=50, blank=True, default='')
    is_trusted = models.BooleanField(default=False, db_index=True)
    trusted_at = models.DateTimeField(null=True, blank=True)
    trust_expires_at = models.DateTimeField(null=True, blank=True)
    is_active = models.BooleanField(default=True, db_index=True)
    last_seen_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = 'device_registrations'
        constraints = [
            models.UniqueConstraint(fields=['user', 'device_id'], name='uniq_user_device'),
        ]
        indexes = [
            models.Index(fields=['user', 'is_active'], name='idx_device_user_active'),
            models.Index(fields=['user', 'device_id', 'is_trusted'], name='idx_device_trust'),
        ]

    def is_currently_trusted(self) -> bool:
        if not self.is_active or not self.is_trusted:
            return False
        if self.trust_expires_at is None:
            return True
        return timezone.now() < self.trust_expires_at

    def __str__(self) -> str:
        return f'{self.user_id}:{self.platform}:{self.device_id}'


class EmailOTP(TimeStampedModel):
    """Purpose-scoped hashed OTP for email verification, new-device login, and password reset."""

    PURPOSE_EMAIL_VERIFICATION = 'email_verification'
    PURPOSE_NEW_DEVICE = 'new_device_login'
    PURPOSE_PASSWORD_RESET = 'password_reset'
    PURPOSE_CHOICES = (
        (PURPOSE_EMAIL_VERIFICATION, 'Email Verification'),
        (PURPOSE_NEW_DEVICE, 'New Device Login'),
        (PURPOSE_PASSWORD_RESET, 'Password Reset'),
    )

    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name='email_otps')
    purpose = models.CharField(max_length=32, choices=PURPOSE_CHOICES, db_index=True)
    otp_hash = models.CharField(max_length=128)
    expires_at = models.DateTimeField(db_index=True)
    used_at = models.DateTimeField(null=True, blank=True)
    attempts = models.PositiveSmallIntegerField(default=0)
    resend_count = models.PositiveSmallIntegerField(default=0)
    last_sent_at = models.DateTimeField(default=timezone.now)

    class Meta:
        db_table = 'email_otps'
        indexes = [
            models.Index(fields=['user', 'purpose', 'expires_at'], name='idx_eotp_user_purpose'),
        ]

    @property
    def is_expired(self) -> bool:
        return timezone.now() >= self.expires_at

    @property
    def is_used(self) -> bool:
        return self.used_at is not None

    def is_valid(self) -> bool:
        return not self.is_expired and not self.is_used and self.attempts < 5


class PasswordResetOTP(TimeStampedModel):
    """Short-lived hashed OTP for secure password recovery."""

    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name='password_reset_otps')
    otp_hash = models.CharField(max_length=128)
    expires_at = models.DateTimeField(db_index=True)
    used_at = models.DateTimeField(null=True, blank=True)
    attempts = models.PositiveSmallIntegerField(default=0)

    class Meta:
        db_table = 'password_reset_otps'
        indexes = [
            models.Index(fields=['user', 'expires_at'], name='idx_otp_user_exp'),
        ]

    @property
    def is_expired(self) -> bool:
        return timezone.now() >= self.expires_at

    @property
    def is_used(self) -> bool:
        return self.used_at is not None

    def is_valid(self) -> bool:
        return not self.is_expired and not self.is_used and self.attempts < 5
