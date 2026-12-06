"""Serializers for user accounts, registration, OTP verification, and devices."""

from rest_framework import serializers

from .models import DeviceRegistration, EmailOTP, User


class UserSerializer(serializers.ModelSerializer):
    has_seeker_profile = serializers.BooleanField(read_only=True)
    has_karigor_profile = serializers.BooleanField(read_only=True)
    primary_avatar_url = serializers.SerializerMethodField()
    current_location = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = [
            'id',
            'name',
            'phone',
            'email',
            'role',
            'preferred_language',
            'is_email_verified',
            'has_seeker_profile',
            'has_karigor_profile',
            'primary_avatar_url',
            'current_location',
            'date_joined',
        ]
        read_only_fields = [
            'id',
            'email',
            'role',
            'is_email_verified',
            'date_joined',
            'has_seeker_profile',
            'has_karigor_profile',
        ]

    def validate_phone(self, value):
        cleaned = (value or '').strip()
        if not cleaned:
            return None
        qs = User.objects.filter(phone=cleaned)
        if self.instance is not None:
            qs = qs.exclude(pk=self.instance.pk)
        if qs.exists():
            raise serializers.ValidationError('এই ফোন নম্বরটি ইতিমধ্যে ব্যবহৃত হয়েছে')
        return cleaned

    def get_primary_avatar_url(self, obj):
        img = (
            obj.profile_images.filter(is_primary=True)
            .exclude(profile_type='karigor_portfolio')
            .order_by('-created_at')
            .first()
        )
        if not img or not img.image:
            return None
        request = self.context.get('request')
        return request.build_absolute_uri(img.image.url) if request else img.image.url

    def get_current_location(self, obj):
        loc = obj.locations.filter(is_current=True).order_by('-created_at').first()
        if not loc:
            return None
        return {
            'id': loc.id,
            'division': loc.division,
            'district': loc.district,
            'upazila': loc.upazila,
            'city': loc.city,
            'area': loc.area,
            'address': loc.address,
            'latitude': loc.latitude,
            'longitude': loc.longitude,
            'is_gps_enabled': loc.is_gps_enabled,
            'location_source': loc.location_source,
        }


class RegisterSerializer(serializers.Serializer):
    name = serializers.CharField(max_length=255)
    email = serializers.EmailField(max_length=255)
    phone = serializers.CharField(max_length=50, required=False, allow_blank=True, allow_null=True)
    password = serializers.CharField(min_length=6, write_only=True)
    confirm_password = serializers.CharField(min_length=6, write_only=True, required=False)
    role = serializers.ChoiceField(choices=[User.ROLE_SEEKER, User.ROLE_KARIGOR])
    preferred_language = serializers.ChoiceField(choices=['en', 'bn'], default='en', required=False)
    device_id = serializers.CharField(max_length=255, required=False, allow_blank=True)
    device_name = serializers.CharField(max_length=120, required=False, allow_blank=True)
    platform = serializers.ChoiceField(
        choices=['android', 'ios', 'web', 'other'], default='android', required=False
    )

    def validate(self, attrs):
        confirm = attrs.get('confirm_password')
        if confirm is not None and attrs['password'] != confirm:
            raise serializers.ValidationError({'confirm_password': 'পাসওয়ার্ড দুটি মিলছে না'})
        return attrs


class VerifyEmailSerializer(serializers.Serializer):
    email = serializers.EmailField()
    otp = serializers.CharField(min_length=4, max_length=10)
    device_id = serializers.CharField(max_length=255, required=False, allow_blank=True)
    device_name = serializers.CharField(max_length=120, required=False, allow_blank=True)
    platform = serializers.ChoiceField(
        choices=['android', 'ios', 'web', 'other'], default='android', required=False
    )


class ResendOTPSerializer(serializers.Serializer):
    email = serializers.EmailField()
    purpose = serializers.ChoiceField(
        choices=[
            EmailOTP.PURPOSE_EMAIL_VERIFICATION,
            EmailOTP.PURPOSE_NEW_DEVICE,
            EmailOTP.PURPOSE_PASSWORD_RESET,
        ],
        default=EmailOTP.PURPOSE_EMAIL_VERIFICATION,
        required=False,
    )


class LoginSerializer(serializers.Serializer):
    email = serializers.EmailField(required=False, allow_blank=True)
    phone = serializers.CharField(required=False, allow_blank=True)
    identifier = serializers.CharField(required=False, allow_blank=True)
    password = serializers.CharField(write_only=True)
    role = serializers.ChoiceField(
        choices=[User.ROLE_SEEKER, User.ROLE_KARIGOR],
        required=False,
        allow_null=True,
    )
    device_id = serializers.CharField(max_length=255, required=False, allow_blank=True)
    device_name = serializers.CharField(max_length=120, required=False, allow_blank=True)
    platform = serializers.ChoiceField(
        choices=['android', 'ios', 'web', 'other'], default='android', required=False
    )

    def validate(self, attrs):
        ident = (
            attrs.get('identifier') or attrs.get('email') or attrs.get('phone') or ''
        ).strip()
        if not ident:
            raise serializers.ValidationError({'email': 'ইমেইল অথবা ফোন নম্বর দিন'})
        attrs['identifier'] = ident
        return attrs


class VerifyDeviceSerializer(serializers.Serializer):
    email = serializers.EmailField()
    otp = serializers.CharField(min_length=4, max_length=10)
    device_id = serializers.CharField(max_length=255)
    device_name = serializers.CharField(max_length=120, required=False, allow_blank=True)
    platform = serializers.ChoiceField(
        choices=['android', 'ios', 'web', 'other'], default='android', required=False
    )


class SwitchRoleSerializer(serializers.Serializer):
    role = serializers.ChoiceField(choices=[User.ROLE_SEEKER, User.ROLE_KARIGOR])
    create_if_missing = serializers.BooleanField(default=True, required=False)


class PasswordResetRequestSerializer(serializers.Serializer):
    email = serializers.EmailField()


class PasswordResetConfirmSerializer(serializers.Serializer):
    email = serializers.EmailField()
    otp = serializers.CharField(min_length=4, max_length=10)
    password = serializers.CharField(min_length=6, write_only=True)
    confirm_password = serializers.CharField(min_length=6, write_only=True, required=False)

    def validate(self, attrs):
        confirm = attrs.get('confirm_password')
        if confirm is not None and attrs['password'] != confirm:
            raise serializers.ValidationError({'confirm_password': 'পাসওয়ার্ড দুটি মিলছে না'})
        return attrs


class DeviceRegistrationSerializer(serializers.ModelSerializer):
    is_currently_trusted = serializers.BooleanField(read_only=True)

    class Meta:
        model = DeviceRegistration
        fields = [
            'id',
            'device_id',
            'device_name',
            'platform',
            'fcm_token',
            'app_version',
            'is_trusted',
            'is_currently_trusted',
            'trusted_at',
            'trust_expires_at',
            'is_active',
            'last_seen_at',
            'created_at',
        ]
        read_only_fields = [
            'id',
            'is_trusted',
            'is_currently_trusted',
            'trusted_at',
            'trust_expires_at',
            'is_active',
            'last_seen_at',
            'created_at',
        ]
