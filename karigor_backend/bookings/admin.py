"""Admin registration for bookings app."""

from django.contrib import admin

from .models import Booking, BookingRequest, Review, ServiceRequest


@admin.register(ServiceRequest)
class ServiceRequestAdmin(admin.ModelAdmin):
    list_display = ('id', 'seeker', 'category', 'budget_amount', 'status', 'created_at')
    list_filter = ('status', 'category')
    search_fields = ('title', 'description', 'address', 'seeker__name')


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
