"""URL routes for authentication, OTP verification, and device management."""

from django.urls import include, re_path
from rest_framework_simplejwt.views import TokenRefreshView

from core.utils import OptionalSlashRouter

from .views import (
    DeviceRegistrationViewSet,
    LoginView,
    LogoutView,
    MeView,
    PasswordResetConfirmView,
    PasswordResetRequestView,
    RegisterView,
    ResendOTPView,
    SwitchRoleView,
    VerifyDeviceView,
    VerifyEmailView,
)

device_router = OptionalSlashRouter()
device_router.register(r'devices', DeviceRegistrationViewSet, basename='device')

urlpatterns = [
    re_path(r'^auth/register/?$', RegisterView.as_view(), name='auth-register'),
    re_path(r'^auth/verify-email/?$', VerifyEmailView.as_view(), name='auth-verify-email'),
    re_path(r'^auth/resend-otp/?$', ResendOTPView.as_view(), name='auth-resend-otp'),
    re_path(r'^auth/login/?$', LoginView.as_view(), name='auth-login'),
    re_path(r'^auth/verify-device/?$', VerifyDeviceView.as_view(), name='auth-verify-device'),
    re_path(r'^auth/logout/?$', LogoutView.as_view(), name='auth-logout'),
    re_path(r'^auth/refresh/?$', TokenRefreshView.as_view(), name='auth-refresh'),
    re_path(r'^auth/me/?$', MeView.as_view(), name='auth-me'),
    re_path(r'^auth/switch-role/?$', SwitchRoleView.as_view(), name='auth-switch-role'),
    re_path(
        r'^auth/password-reset/request/?$',
        PasswordResetRequestView.as_view(),
        name='auth-password-reset-request',
    ),
    re_path(
        r'^auth/password-reset/confirm/?$',
        PasswordResetConfirmView.as_view(),
        name='auth-password-reset-confirm',
    ),
    re_path(
        r'^auth/forgot-password/?$',
        PasswordResetConfirmView.as_view(),
        name='auth-forgot-password',
    ),
    re_path(r'^', include(device_router.urls)),
]
