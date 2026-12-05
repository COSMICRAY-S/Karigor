"""Admin registration for accounts models."""

from django.contrib import admin
from django.contrib.auth.admin import UserAdmin as BaseUserAdmin

from .models import DeviceRegistration, EmailOTP, PasswordResetOTP, User


@admin.register(User)
class UserAdmin(BaseUserAdmin):
    list_display = (
        'id',
        'email',
        'phone',
        'name',
        'role',
        'is_email_verified',
        'is_active',
        'is_staff',
    )
    list_filter = ('role', 'is_email_verified', 'is_active', 'is_staff')
    search_fields = ('email', 'phone', 'name')
    ordering = ('-date_joined',)
    fieldsets = (
        (None, {'fields': ('email', 'phone', 'password')}),
        ('Personal Info', {'fields': ('name', 'role', 'preferred_language')}),
        (
            'Verification & Permissions',
            {
                'fields': (
                    'is_email_verified',
                    'email_verified_at',
                    'is_active',
                    'is_staff',
                    'is_superuser',
                    'groups',
                    'user_permissions',
                )
            },
        ),
    )
    add_fieldsets = (
        (
            None,
            {
                'classes': ('wide',),
                'fields': ('email', 'phone', 'name', 'role', 'password1', 'password2'),
            },
        ),
    )


@admin.register(DeviceRegistration)
class DeviceRegistrationAdmin(admin.ModelAdmin):
    list_display = (
        'id',
        'user',
        'platform',
        'device_name',
        'device_id',
        'is_trusted',
        'trust_expires_at',
        'is_active',
    )
    list_filter = ('platform', 'is_trusted', 'is_active')
    search_fields = ('user__email', 'user__phone', 'device_id', 'device_name')


@admin.register(EmailOTP)
class EmailOTPAdmin(admin.ModelAdmin):
    list_display = ('id', 'user', 'purpose', 'expires_at', 'used_at', 'attempts', 'resend_count')
    list_filter = ('purpose', 'used_at')


@admin.register(PasswordResetOTP)
class PasswordResetOTPAdmin(admin.ModelAdmin):
    list_display = ('id', 'user', 'expires_at', 'used_at', 'attempts')
    list_filter = ('used_at',)
