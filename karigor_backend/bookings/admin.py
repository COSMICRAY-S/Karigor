"""Admin registration for bookings app."""

from django.contrib import admin

from .models import (
    Booking,
    BookingRequest,
    Review,
    ServiceApplication,
    ServiceRequest,
    ServiceRequestImage,
)


@admin.register(ServiceRequest)
class ServiceRequestAdmin(admin.ModelAdmin):
    list_display = ('id', 'title', 'seeker', 'category', 'selected_karigor', 'budget_amount', 'status', 'is_archived', 'created_at')
    list_filter = ('status', 'is_archived', 'category')
    search_fields = ('title', 'description', 'address', 'city', 'area', 'seeker__name')


@admin.register(ServiceRequestImage)
class ServiceRequestImageAdmin(admin.ModelAdmin):
    list_display = ('id', 'service_request', 'caption', 'created_at')


@admin.register(ServiceApplication)
class ServiceApplicationAdmin(admin.ModelAdmin):
    list_display = ('id', 'service_request', 'karigor', 'proposed_amount', 'status', 'created_at')
    list_filter = ('status',)
    search_fields = ('message', 'karigor__name', 'service_request__title')


@admin.register(BookingRequest)
class BookingRequestAdmin(admin.ModelAdmin):
    list_display = ('id', 'seeker', 'karigor', 'proposed_amount', 'status', 'created_at')
    list_filter = ('status',)
    search_fields = ('description', 'location', 'seeker__name', 'karigor__name')


@admin.register(Booking)
class BookingAdmin(admin.ModelAdmin):
    list_display = ('id', 'seeker', 'karigor', 'agreed_amount', 'status', 'created_at')
    list_filter = ('status',)


@admin.register(Review)
class ReviewAdmin(admin.ModelAdmin):
    list_display = ('id', 'seeker', 'karigor', 'rating', 'created_at')
    list_filter = ('rating',)
    search_fields = ('comment', 'seeker__name', 'karigor__name')
