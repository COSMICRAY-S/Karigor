"""Serializers for ServiceRequest, BookingRequest, Booking, and Review."""

from rest_framework import serializers

from .models import Booking, BookingRequest, Review, ServiceRequest


class ServiceRequestSerializer(serializers.ModelSerializer):
    seeker_name = serializers.CharField(source='seeker.name', read_only=True)
    category_name_en = serializers.CharField(source='category.name_en', read_only=True)
    category_name_bn = serializers.CharField(source='category.name_bn', read_only=True)

    class Meta:
        model = ServiceRequest
        fields = [
            'id',
            'seeker',
            'seeker_name',
            'category',
            'category_name_en',
            'category_name_bn',
            'target_karigor',
            'title',
            'description',
            'address',
            'latitude',
            'longitude',
            'budget_amount',
            'preferred_time',
            'status',
            'created_at',
            'updated_at',
        ]
        read_only_fields = ['id', 'seeker', 'status', 'created_at', 'updated_at']


class BookingRequestSerializer(serializers.ModelSerializer):
    """Serializer supporting both rich DRF fields and legacy Flutter /api/jobs keys."""

    seeker_id = serializers.IntegerField(source='seeker.id', read_only=True)
    karigor_id = serializers.IntegerField(source='karigor.id', read_only=True)
    seeker_name = serializers.CharField(source='seeker.name', read_only=True)
    seeker_phone = serializers.CharField(source='seeker.phone', read_only=True)
    karigor_name = serializers.CharField(source='karigor.name', read_only=True)
    karigor_phone = serializers.CharField(source='karigor.phone', read_only=True)
    amount = serializers.DecimalField(
        source='proposed_amount',
        max_digits=10,
        decimal_places=2,
        read_only=True,
    )
    booking_id = serializers.SerializerMethodField()

    class Meta:
        model = BookingRequest
        fields = [
            'id',
            'service_request',
            'seeker_id',
            'karigor_id',
            'seeker_name',
            'seeker_phone',
            'karigor_name',
            'karigor_phone',
            'description',
            'location',
            'latitude',
            'longitude',
            'proposed_amount',
            'amount',
            'status',
            'responded_at',
            'completed_at',
            'cancellation_reason',
            'booking_id',
            'created_at',
            'updated_at',
        ]

    def get_booking_id(self, obj):
        return obj.booking.id if hasattr(obj, 'booking') else None


class BookingRequestCreateSerializer(serializers.Serializer):
    karigor_id = serializers.IntegerField(min_value=1)
    seeker_id = serializers.IntegerField(min_value=1, required=False)
    service_request = serializers.IntegerField(min_value=1, required=False, allow_null=True)
    description = serializers.CharField()
    location = serializers.CharField(max_length=255, required=False, allow_blank=True, default='')
    latitude = serializers.FloatField(required=False, allow_null=True)
    longitude = serializers.FloatField(required=False, allow_null=True)
    amount = serializers.DecimalField(max_digits=10, decimal_places=2, min_value=0, required=False)
    proposed_amount = serializers.DecimalField(max_digits=10, decimal_places=2, min_value=0, required=False)


class BookingSerializer(serializers.ModelSerializer):
    seeker_name = serializers.CharField(source='seeker.name', read_only=True)
    seeker_phone = serializers.CharField(source='seeker.phone', read_only=True)
    karigor_name = serializers.CharField(source='karigor.name', read_only=True)
    karigor_phone = serializers.CharField(source='karigor.phone', read_only=True)
    has_review = serializers.SerializerMethodField()

    class Meta:
        model = Booking
        fields = [
            'id',
            'booking_request',
            'service_request',
            'seeker',
            'seeker_name',
            'seeker_phone',
            'karigor',
            'karigor_name',
            'karigor_phone',
            'agreed_amount',
            'scheduled_at',
            'location',
            'status',
            'started_at',
            'completed_at',
            'cancelled_at',
            'notes',
            'has_review',
            'created_at',
            'updated_at',
        ]

    def get_has_review(self, obj) -> bool:
        return hasattr(obj, 'review')


class ReviewSerializer(serializers.ModelSerializer):
    seeker_name = serializers.CharField(source='seeker.name', read_only=True)
    karigor_name = serializers.CharField(source='karigor.name', read_only=True)

    class Meta:
        model = Review
        fields = [
            'id',
            'booking',
            'booking_request',
            'seeker',
            'seeker_name',
            'karigor',
            'karigor_name',
            'rating',
            'comment',
            'created_at',
        ]
        read_only_fields = ['id', 'seeker', 'karigor', 'created_at']


class ReviewCreateSerializer(serializers.Serializer):
    seeker_id = serializers.IntegerField(min_value=1, required=False)
    booking_id = serializers.IntegerField(min_value=1, required=False, allow_null=True)
    rating = serializers.IntegerField(min_value=1, max_value=5)
    comment = serializers.CharField()
