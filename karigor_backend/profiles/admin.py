"""Admin registrations for profiles app."""

from django.contrib import admin

from .models import (
    KarigorProfile,
    KarigorSkill,
    ProfileImage,
    SeekerProfile,
    ServiceCategory,
    Skill,
    UserLocation,
)


@admin.register(ServiceCategory)
class ServiceCategoryAdmin(admin.ModelAdmin):
    list_display = ('id', 'slug', 'name_en', 'name_bn', 'sort_order', 'is_active')
    list_filter = ('is_active',)
    search_fields = ('slug', 'name_en', 'name_bn')


@admin.register(Skill)
class SkillAdmin(admin.ModelAdmin):
    list_display = ('id', 'slug', 'name_en', 'name_bn', 'category', 'is_active')
    list_filter = ('category', 'is_active')
    search_fields = ('slug', 'name_en', 'name_bn')


@admin.register(SeekerProfile)
class SeekerProfileAdmin(admin.ModelAdmin):
    list_display = ('id', 'user', 'city', 'area', 'total_requests', 'completed_bookings')
    search_fields = ('user__name', 'user__phone', 'city', 'area')


@admin.register(KarigorProfile)
class KarigorProfileAdmin(admin.ModelAdmin):
    list_display = (
        'id',
        'user',
        'service_category',
        'is_verified',
        'is_online',
        'rating',
        'review_count',
    )
    list_filter = ('is_verified', 'verification_status', 'is_online', 'primary_category')
    search_fields = ('user__name', 'user__phone', 'service_category', 'bio')


@admin.register(KarigorSkill)
class KarigorSkillAdmin(admin.ModelAdmin):
    list_display = ('id', 'karigor', 'skill', 'proficiency_level', 'years_experience', 'is_primary')


@admin.register(UserLocation)
class UserLocationAdmin(admin.ModelAdmin):
    list_display = ('id', 'user', 'role_context', 'latitude', 'longitude', 'is_current')
    list_filter = ('role_context', 'is_current')


@admin.register(ProfileImage)
class ProfileImageAdmin(admin.ModelAdmin):
    list_display = ('id', 'user', 'profile_type', 'is_primary', 'created_at')
    list_filter = ('profile_type', 'is_primary')
