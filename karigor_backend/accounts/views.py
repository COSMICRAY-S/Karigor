"""API views for authentication, user profile switching, and device registration."""

from rest_framework import generics, permissions, status, viewsets
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.tokens import RefreshToken

from core.permissions import IsOwner

from .models import DeviceRegistration
from .serializers import (
    DeviceRegistrationSerializer,
    LoginSerializer,
    PasswordResetConfirmSerializer,
    PasswordResetRequestSerializer,
    RegisterSerializer,
    SwitchRoleSerializer,
    UserSerializer,
)
from .services import AuthService


class RegisterView(APIView):
    """POST /api/auth/register — create user account and initial role profile."""

    permission_classes = [permissions.AllowAny]

    def post(self, request):
        serializer = RegisterSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user, tokens = AuthService.register_user(**serializer.validated_data)
        return Response(
            {
                'user': UserSerializer(user, context={'request': request}).data,
                **tokens,
            },
            status=status.HTTP_201_CREATED,
        )


class LoginView(APIView):
    """POST /api/auth/login — authenticate via phone or email."""

    permission_classes = [permissions.AllowAny]

    def post(self, request):
        serializer = LoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user, tokens = AuthService.authenticate_user(
            identifier=serializer.validated_data['identifier'],
            password=serializer.validated_data['password'],
            role=serializer.validated_data.get('role'),
        )
        return Response(
            {
                'user': UserSerializer(user, context={'request': request}).data,
                **tokens,
            },
            status=status.HTTP_200_OK,
        )


class LogoutView(APIView):
    """POST /api/auth/logout — blacklist refresh token and optionally deactivate device."""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        refresh_token = request.data.get('refresh')
        if refresh_token:
            try:
                token = RefreshToken(refresh_token)
                token.blacklist()
            except Exception:
                pass

        device_id = request.data.get('device_id')
        if device_id:
            DeviceRegistration.objects.filter(
                user=request.user, device_id=str(device_id).strip()
            ).update(is_active=False)

        return Response({'message': 'সফলভাবে লগআউট সম্পন্ন হয়েছে'}, status=status.HTTP_200_OK)


class MeView(generics.RetrieveUpdateAPIView):
    """GET/PATCH /api/auth/me — inspect or update authenticated user's base account fields."""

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
    """POST /api/auth/password-reset/request — generate OTP for password recovery."""

    permission_classes = [permissions.AllowAny]

    def post(self, request):
        serializer = PasswordResetRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        _, raw_otp = AuthService.create_password_reset_otp(serializer.validated_data['email'])
        payload = {'message': 'পাসওয়ার্ড রিসেট OTP পাঠানো হয়েছে'}
        if AuthService.should_expose_debug_otp():
            payload['debug_otp'] = raw_otp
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
    """CRUD /api/devices/ — register and manage authenticated user's devices."""

    serializer_class = DeviceRegistrationSerializer
    permission_classes = [permissions.IsAuthenticated, IsOwner]
    filterset_fields = ['platform', 'is_active']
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
            fcm_token=serializer.validated_data.get('fcm_token', ''),
            app_version=serializer.validated_data.get('app_version', ''),
        )
        return Response(
            self.get_serializer(device).data,
            status=status.HTTP_201_CREATED,
        )
