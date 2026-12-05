"""Serializers for user accounts, authentication, OTP recovery, and devices."""

from rest_framework import serializers

from .models import DeviceRegistration, User


class UserSerializer(serializers.ModelSerializer):
    has_seeker_profile = serializers.BooleanField(read_only=True)
    has_karigor_profile = serializers.BooleanField(read_only=True)
    primary_avatar_url = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = [
            'id',
            'name',
            'phone',
            'email',
            'role',
            'preferred_language',
            'has_seeker_profile',
            'has_karigor_profile',
            'primary_avatar_url',
            'date_joined',
        ]
        read_only_fields = ['id', 'date_joined', 'has_seeker_profile', 'has_karigor_profile']

    def get_primary_avatar_url(self, obj):
        img = (
            obj.profile_images.filter(is_primary=True).order_by('-created_at').first()
        )
        if not img or not img.image:
            return None
        request = self.context.get('request')
        if request:
            return request.build_absolute_uri(img.image.url)
        return img.image.url


class RegisterSerializer(serializers.Serializer):
    name = serializers.CharField(max_length=255)
    phone = serializers.CharField(max_length=50)
    email = serializers.EmailField(max_length=255)
    password = serializers.CharField(min_length=4, write_only=True)
    role = serializers.ChoiceField(choices=[User.ROLE_SEEKER, User.ROLE_KARIGOR])
    preferred_language = serializers.ChoiceField(choices=['en', 'bn'], default='en', required=False)


class LoginSerializer(serializers.Serializer):
    # Supports 'phone' (legacy Flutter) or 'identifier' (email/phone)
    phone = serializers.CharField(required=False, allow_blank=True)
    identifier = serializers.CharField(required=False, allow_blank=True)
    password = serializers.CharField(write_only=True)
    role = serializers.ChoiceField(
        choices=[User.ROLE_SEEKER, User.ROLE_KARIGOR],
        required=False,
        allow_null=True,
    )

    def validate(self, attrs):
        ident = (attrs.get('identifier') or attrs.get('phone') or '').strip()
        if not ident:
            raise serializers.ValidationError({'phone': 'ফোন নম্বর অথবা ইমেইল দিন'})
        attrs['identifier'] = ident
        return attrs


class SwitchRoleSerializer(serializers.Serializer):
    role = serializers.ChoiceField(choices=[User.ROLE_SEEKER, User.ROLE_KARIGOR])
    create_if_missing = serializers.BooleanField(default=True, required=False)


class PasswordResetRequestSerializer(serializers.Serializer):
    email = serializers.EmailField()


class PasswordResetConfirmSerializer(serializers.Serializer):
    email = serializers.EmailField()
    otp = serializers.CharField(min_length=4, max_length=10)
    password = serializers.CharField(min_length=4, write_only=True)


class DeviceRegistrationSerializer(serializers.ModelSerializer):
    class Meta:
        model = DeviceRegistration
        fields = [
            'id',
            'device_id',
            'platform',
            'fcm_token',
            'app_version',
            'is_active',
            'last_seen_at',
            'created_at',
        ]
        read_only_fields = ['id', 'is_active', 'last_seen_at', 'created_at']
