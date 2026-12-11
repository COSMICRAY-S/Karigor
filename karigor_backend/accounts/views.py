"""API views for registration, email/device OTP verification, login, and devices."""

from rest_framework import generics, permissions, status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.tokens import RefreshToken

from core.permissions import IsOwner

from .models import DeviceRegistration, EmailOTP, User
from .serializers import (
    DeviceRegistrationSerializer,
    LoginSerializer,
    PasswordResetConfirmSerializer,
    PasswordResetRequestSerializer,
    RegisterSerializer,
    ResendOTPSerializer,
    SwitchRoleSerializer,
    UserSerializer,
    VerifyDeviceSerializer,
    VerifyEmailSerializer,
)
from .services import AuthService


class RegisterView(APIView):
    """POST /api/auth/register — create a user, optionally sending email OTP."""

    permission_classes = [permissions.AllowAny]

    def post(self, request):
        serializer = RegisterSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        data.pop('confirm_password', None)
        user, auth_result = AuthService.register_user(**data)

        if isinstance(auth_result, dict):
            return Response(
                {
                    'user': UserSerializer(user, context={'request': request}).data,
                    **auth_result,
                    'requires_verification': False,
                    'message': 'নিবন্ধন সফল হয়েছে।',
                },
                status=status.HTTP_201_CREATED,
            )

        payload = {
            'requires_verification': True,
            'email': user.email,
            'role': user.role,
            'message': 'নিবন্ধন সফল হয়েছে। আপনার ইমেইলে পাঠানো OTP কোড দিয়ে অ্যাকাউন্ট যাচাই করুন।',
        }
        return Response(payload, status=status.HTTP_201_CREATED)


class VerifyEmailView(APIView):
    """POST /api/auth/verify-email — verify email OTP, activate account, and issue tokens."""

    permission_classes = [permissions.AllowAny]

    def post(self, request):
        serializer = VerifyEmailSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user, tokens = AuthService.verify_registration_email(**serializer.validated_data)
        return Response(
            {
                'user': UserSerializer(user, context={'request': request}).data,
                **tokens,
                'message': 'ইমেইল সফলভাবে যাচাই হয়েছে।',
            },
            status=status.HTTP_200_OK,
        )


class ResendOTPView(APIView):
    """POST /api/auth/resend-otp — resend OTP with cooldown & window rate limiting."""

    permission_classes = [permissions.AllowAny]

    def post(self, request):
        serializer = ResendOTPSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        email = serializer.validated_data['email'].strip().lower()
        purpose = serializer.validated_data.get('purpose', EmailOTP.PURPOSE_EMAIL_VERIFICATION)

        user = User.objects.filter(email__iexact=email).first()
        if user is None:
            raise ValidationError({'email': 'এই ইমেইলটি নিবন্ধিত নয়'})

        AuthService.issue_email_otp(user, purpose, is_resend=True)
        payload = {'message': 'নতুন OTP আপনার ইমেইলে পাঠানো হয়েছে।', 'email': user.email}
        return Response(payload, status=status.HTTP_200_OK)


class LoginView(APIView):
    """POST /api/auth/login — authenticate email/phone + password and enforce device trust."""

    permission_classes = [permissions.AllowAny]

    def post(self, request):
        serializer = LoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        result = AuthService.authenticate_user(
            identifier=data['identifier'],
            password=data['password'],
            role=data.get('role'),
            device_id=data.get('device_id'),
            device_name=data.get('device_name', ''),
            platform=data.get('platform', 'android'),
        )

        if result.get('requires_email_verification'):
            return Response(result, status=status.HTTP_403_FORBIDDEN)
        if result.get('requires_device_verification'):
            return Response(result, status=status.HTTP_202_ACCEPTED)

        user = result.pop('user')
        return Response(
            {
                'user': UserSerializer(user, context={'request': request}).data,
                **result,
            },
            status=status.HTTP_200_OK,
        )


class VerifyDeviceView(APIView):
    """POST /api/auth/verify-device — verify new-device OTP, trust device, and issue tokens."""

    permission_classes = [permissions.AllowAny]

    def post(self, request):
        serializer = VerifyDeviceSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user, tokens = AuthService.verify_new_device_login(**serializer.validated_data)
        return Response(
            {
                'user': UserSerializer(user, context={'request': request}).data,
                'device_trusted': True,
                **tokens,
            },
            status=status.HTTP_200_OK,
        )


class LogoutView(APIView):
    """POST /api/auth/logout — blacklist refresh token while preserving trusted device & user data."""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        refresh_token = request.data.get('refresh')
        if refresh_token:
            try:
                token = RefreshToken(refresh_token)
                token.blacklist()
            except Exception:
                pass

        return Response({'message': 'সফলভাবে লগআউট সম্পন্ন হয়েছে'}, status=status.HTTP_200_OK)


class MeView(generics.RetrieveUpdateAPIView):
    """GET/PATCH /api/auth/me — restore or update authenticated user state."""

    serializer_class = UserSerializer
    permission_classes = [permissions.IsAuthenticated]

    def get_object(self):
        return self.request.user


class SwitchRoleView(APIView):
    """POST /api/auth/switch-role — switch active role between seeker and karigor."""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        serializer = SwitchRoleSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user, tokens = AuthService.switch_active_role(
            request.user,
            serializer.validated_data['role'],
            create_if_missing=serializer.validated_data.get('create_if_missing', True),
        )
        return Response(
            {
                'user': UserSerializer(user, context={'request': request}).data,
                **tokens,
            },
            status=status.HTTP_200_OK,
        )


class PasswordResetRequestView(APIView):
    """POST /api/auth/password-reset/request — send password reset OTP email."""

    permission_classes = [permissions.AllowAny]

    def post(self, request):
        serializer = PasswordResetRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        AuthService.create_password_reset_otp(serializer.validated_data['email'])
        payload = {'message': 'পাসওয়ার্ড রিসেট OTP পাঠানো হয়েছে'}
        return Response(payload, status=status.HTTP_200_OK)


class PasswordResetConfirmView(APIView):
    """POST /api/auth/password-reset/confirm & /api/auth/forgot-password — verify OTP & reset."""

    permission_classes = [permissions.AllowAny]

    def post(self, request):
        serializer = PasswordResetConfirmSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        AuthService.confirm_password_reset(
            email=serializer.validated_data['email'],
            otp=serializer.validated_data['otp'],
            new_password=serializer.validated_data['password'],
        )
        return Response(
            {'message': 'পাসওয়ার্ড সফলভাবে পরিবর্তন করা হয়েছে'},
            status=status.HTTP_200_OK,
        )


class DeviceRegistrationViewSet(viewsets.ModelViewSet):
    """CRUD /api/devices/ — manage registered & trusted devices for authenticated user."""

    serializer_class = DeviceRegistrationSerializer
    permission_classes = [permissions.IsAuthenticated, IsOwner]
    filterset_fields = ['platform', 'is_active', 'is_trusted']
    ordering_fields = ['last_seen_at', 'created_at']

    def get_queryset(self):
        return DeviceRegistration.objects.filter(user=self.request.user)

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        device = AuthService.register_device(
            request.user,
            device_id=serializer.validated_data['device_id'],
            platform=serializer.validated_data.get('platform', 'android'),
            device_name=serializer.validated_data.get('device_name', ''),
            fcm_token=serializer.validated_data.get('fcm_token', ''),
            app_version=serializer.validated_data.get('app_version', ''),
        )
        return Response(
            self.get_serializer(device).data,
            status=status.HTTP_201_CREATED,
        )

    @action(detail=True, methods=['post'])
    def revoke(self, request, pk=None):
        device = self.get_object()
        device.is_trusted = False
        device.is_active = False
        device.save(update_fields=['is_trusted', 'is_active', 'updated_at'])
        return Response({'message': 'Device trust revoked.'})
