"""Serializers for ServiceRequest, ServiceRequestImage, ServiceApplication, BookingRequest, Booking, and Review."""

from rest_framework import serializers

from messaging.models import Conversation
from profiles.bangladesh_locations import normalize_admin_location

from .models import (
    Booking,
    BookingRequest,
    Review,
    ServiceApplication,
    ServiceRequest,
    ServiceRequestImage,
)


def _get_user_avatar_url(user, request=None):
    if not user:
        return None
    images = [i for i in user.profile_images.all() if i.profile_type != 'karigor_portfolio']
    chosen = next((i for i in images if i.is_primary), None) or next(iter(images), None)
    if not chosen or not chosen.image:
        return None
    return request.build_absolute_uri(chosen.image.url) if request else chosen.image.url


class ServiceRequestImageSerializer(serializers.ModelSerializer):
    image_url = serializers.SerializerMethodField()

    class Meta:
        model = ServiceRequestImage
        fields = ['id', 'service_request', 'image', 'image_url', 'caption', 'created_at']
        read_only_fields = ['id', 'service_request', 'image_url', 'created_at']

    def get_image_url(self, obj):
        if not obj.image:
            return None
        request = self.context.get('request')
        return request.build_absolute_uri(obj.image.url) if request else obj.image.url


class ServiceApplicationSerializer(serializers.ModelSerializer):
    karigor_name = serializers.CharField(source='karigor.name', read_only=True)
    karigor_avatar_url = serializers.SerializerMethodField()
    karigor_title = serializers.SerializerMethodField()
    karigor_category = serializers.SerializerMethodField()
    karigor_rating = serializers.SerializerMethodField()
    karigor_review_count = serializers.SerializerMethodField()
    karigor_experience_years = serializers.SerializerMethodField()
    karigor_is_verified = serializers.SerializerMethodField()
    service_request_title = serializers.CharField(source='service_request.title', read_only=True)
    service_request_status = serializers.CharField(source='service_request.status', read_only=True)
    service_request_location = serializers.SerializerMethodField()
    seeker_id = serializers.IntegerField(source='service_request.seeker_id', read_only=True)
    seeker_name = serializers.CharField(source='service_request.seeker.name', read_only=True)
    booking_id = serializers.SerializerMethodField()

    class Meta:
        model = ServiceApplication
        fields = [
            'id',
            'service_request',
            'service_request_title',
            'service_request_status',
            'service_request_location',
            'seeker_id',
            'seeker_name',
            'karigor',
            'karigor_name',
            'karigor_avatar_url',
            'karigor_title',
            'karigor_category',
            'karigor_rating',
            'karigor_review_count',
            'karigor_experience_years',
            'karigor_is_verified',
            'proposed_amount',
            'message',
            'estimated_duration',
            'status',
            'responded_at',
            'booking_id',
            'created_at',
            'updated_at',
        ]
        read_only_fields = ['id', 'karigor', 'status', 'responded_at', 'created_at', 'updated_at']

    def get_service_request_location(self, obj):
        sr = obj.service_request
        request = self.context.get('request')
        user = getattr(request, 'user', None)
        can_view_exact = bool(
            obj.status == 'accepted'
            or (
                user
                and user.is_authenticated
                and (user.is_staff or user.id == sr.seeker_id or user.id == sr.selected_karigor_id)
            )
        )
        if can_view_exact and sr.address:
            return sr.address
        parts = [p for p in [sr.area, sr.upazila, sr.district or sr.city] if p]
        return ', '.join(dict.fromkeys(parts))

    def get_karigor_avatar_url(self, obj):
        return _get_user_avatar_url(obj.karigor, self.context.get('request'))

    def _kp(self, obj):
        return getattr(obj.karigor, 'karigor_profile', None)

    def get_karigor_title(self, obj):
        kp = self._kp(obj)
        return kp.professional_title if kp else ''

    def get_karigor_category(self, obj):
        kp = self._kp(obj)
        return kp.service_category if kp else ''

    def get_karigor_rating(self, obj):
        kp = self._kp(obj)
        return float(kp.rating) if kp else 0.0

    def get_karigor_review_count(self, obj):
        kp = self._kp(obj)
        return kp.review_count if kp else 0

    def get_karigor_experience_years(self, obj):
        kp = self._kp(obj)
        return kp.experience_years if kp else 0

    def get_karigor_is_verified(self, obj):
        kp = self._kp(obj)
        return kp.is_verified if kp else False

    def get_booking_id(self, obj):
        return obj.booking.id if hasattr(obj, 'booking') and obj.booking else None


class ServiceApplicationCreateSerializer(serializers.Serializer):
    service_request = serializers.IntegerField(min_value=1, required=False)
    proposed_amount = serializers.DecimalField(
        max_digits=10, decimal_places=2, min_value=0, required=False
    )
    message = serializers.CharField(required=False, allow_blank=True, default='')
    estimated_duration = serializers.CharField(
        max_length=100, required=False, allow_blank=True, default=''
    )


class ServiceRequestSerializer(serializers.ModelSerializer):
    seeker_name = serializers.CharField(source='seeker.name', read_only=True)
    seeker_avatar_url = serializers.SerializerMethodField()
    seeker_division = serializers.SerializerMethodField()
    seeker_district = serializers.SerializerMethodField()
    seeker_upazila = serializers.SerializerMethodField()
    seeker_city = serializers.SerializerMethodField()
    seeker_area = serializers.SerializerMethodField()
    category_name_en = serializers.CharField(source='category.name_en', read_only=True)
    category_name_bn = serializers.CharField(source='category.name_bn', read_only=True)
    required_skill_name_en = serializers.CharField(source='required_skill.name_en', read_only=True)
    required_skill_name_bn = serializers.CharField(source='required_skill.name_bn', read_only=True)
    selected_karigor_name = serializers.CharField(source='selected_karigor.name', read_only=True)
    selected_karigor_avatar_url = serializers.SerializerMethodField()
    images = ServiceRequestImageSerializer(many=True, read_only=True)
    applications_count = serializers.SerializerMethodField()
    my_application = serializers.SerializerMethodField()
    active_booking_id = serializers.SerializerMethodField()
    conversation_id = serializers.SerializerMethodField()
    distance = serializers.SerializerMethodField()

    class Meta:
        model = ServiceRequest
        fields = [
            'id',
            'seeker',
            'seeker_name',
            'seeker_avatar_url',
            'seeker_division',
            'seeker_district',
            'seeker_upazila',
            'seeker_city',
            'seeker_area',
            'category',
            'category_name_en',
            'category_name_bn',
            'required_skill',
            'required_skill_name',
            'required_skill_name_en',
            'required_skill_name_bn',
            'target_karigor',
            'selected_karigor',
            'selected_karigor_name',
            'selected_karigor_avatar_url',
            'title',
            'description',
            'address',
            'division',
            'district',
            'upazila',
            'city',
            'area',
            'latitude',
            'longitude',
            'distance',
            'budget_amount',
            'preferred_time',
            'status',
            'is_archived',
            'archived_at',
            'completed_at',
            'cancelled_at',
            'images',
            'applications_count',
            'my_application',
            'active_booking_id',
            'conversation_id',
            'created_at',
            'updated_at',
        ]
        read_only_fields = [
            'id',
            'seeker',
            'selected_karigor',
            'status',
            'is_archived',
            'archived_at',
            'completed_at',
            'cancelled_at',
            'created_at',
            'updated_at',
        ]

    def get_seeker_avatar_url(self, obj):
        return _get_user_avatar_url(obj.seeker, self.context.get('request'))

    def get_seeker_division(self, obj):
        sp = getattr(obj.seeker, 'seeker_profile', None)
        return (sp.division if sp else '') or obj.division

    def get_seeker_district(self, obj):
        sp = getattr(obj.seeker, 'seeker_profile', None)
        return (sp.district if sp else '') or obj.district

    def get_seeker_upazila(self, obj):
        sp = getattr(obj.seeker, 'seeker_profile', None)
        return (sp.upazila if sp else '') or obj.upazila

    def get_seeker_city(self, obj):
        sp = getattr(obj.seeker, 'seeker_profile', None)
        return (sp.city if sp else '') or obj.city

    def get_seeker_area(self, obj):
        sp = getattr(obj.seeker, 'seeker_profile', None)
        return (sp.area if sp else '') or obj.area

    def get_distance(self, obj):
        dist = getattr(obj, '_computed_distance', None)
        if dist is None:
            return None
        return round(float(dist), 2)

    def validate(self, attrs):
        if any(k in attrs for k in ('division', 'district', 'upazila')):
            div = attrs.get('division', self.instance.division if self.instance else '')
            dist = attrs.get('district', self.instance.district if self.instance else '')
            up = attrs.get('upazila', self.instance.upazila if self.instance else '')
            nd, ndist, nup = normalize_admin_location(division=div, district=dist, upazila=up)
            attrs['division'] = nd
            attrs['district'] = ndist
            attrs['upazila'] = nup
            if not attrs.get('city') and ndist:
                attrs['city'] = ndist
        lat = attrs.get('latitude')
        lng = attrs.get('longitude')
        if (lat is not None and not (-90 <= float(lat) <= 90)) or (
            lng is not None and not (-180 <= float(lng) <= 180)
        ):
            raise serializers.ValidationError({'location': 'Invalid coordinates.'})
        return attrs

    def to_representation(self, instance):
        data = super().to_representation(instance)
        request = self.context.get('request')
        user = getattr(request, 'user', None)
        can_view_exact = bool(
            user
            and user.is_authenticated
            and (
                user.is_staff
                or user.id == instance.seeker_id
                or user.id == instance.selected_karigor_id
                or user.id == instance.target_karigor_id
            )
        )
        if not can_view_exact:
            # Protect exact street address and private home coordinates before booking confirmation
            data['address'] = ''
            data['latitude'] = None
            data['longitude'] = None
        return data

    def get_selected_karigor_avatar_url(self, obj):
        return _get_user_avatar_url(obj.selected_karigor, self.context.get('request'))

    def get_applications_count(self, obj) -> int:
        return obj.applications.filter(status__in=['pending', 'accepted']).count()

    def get_my_application(self, obj):
        request = self.context.get('request')
        if not request or not request.user or not request.user.is_authenticated:
            return None
        app = obj.applications.filter(karigor=request.user).order_by('-created_at').first()
        if not app:
            return None
        return {
            'id': app.id,
            'status': app.status,
            'proposed_amount': str(app.proposed_amount),
            'message': app.message,
            'estimated_duration': app.estimated_duration,
            'created_at': app.created_at,
        }

    def get_active_booking_id(self, obj):
        bk = obj.bookings.exclude(status='cancelled').order_by('-created_at').first()
        return bk.id if bk else None

    def get_conversation_id(self, obj):
        request = self.context.get('request')
        if not request or not request.user or not request.user.is_authenticated or not obj.selected_karigor_id:
            return None
        if request.user.id not in (obj.seeker_id, obj.selected_karigor_id) and not request.user.is_staff:
            return None
        conv = Conversation.objects.filter(
            seeker_id=obj.seeker_id, karigor_id=obj.selected_karigor_id
        ).first()
        return conv.id if conv else None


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
    seeker_avatar_url = serializers.SerializerMethodField()
    karigor_name = serializers.CharField(source='karigor.name', read_only=True)
    karigor_phone = serializers.CharField(source='karigor.phone', read_only=True)
    karigor_avatar_url = serializers.SerializerMethodField()
    karigor_category = serializers.SerializerMethodField()
    service_request_title = serializers.CharField(source='service_request.title', read_only=True)
    service_request_description = serializers.CharField(
        source='service_request.description', read_only=True
    )
    conversation_id = serializers.SerializerMethodField()
    has_review = serializers.SerializerMethodField()

    class Meta:
        model = Booking
        fields = [
            'id',
            'booking_request',
            'application',
            'service_request',
            'service_request_title',
            'service_request_description',
            'seeker',
            'seeker_name',
            'seeker_phone',
            'seeker_avatar_url',
            'karigor',
            'karigor_name',
            'karigor_phone',
            'karigor_avatar_url',
            'karigor_category',
            'agreed_amount',
            'scheduled_at',
            'location',
            'status',
            'started_at',
            'completed_at',
            'cancelled_at',
            'notes',
            'conversation_id',
            'has_review',
            'created_at',
            'updated_at',
        ]

    def get_seeker_avatar_url(self, obj):
        return _get_user_avatar_url(obj.seeker, self.context.get('request'))

    def get_service_request_location(self, obj):
        sr = obj.service_request
        request = self.context.get('request')
        user = getattr(request, 'user', None)
        can_view_exact = bool(
            obj.status == 'accepted'
            or (
                user
                and user.is_authenticated
                and (user.is_staff or user.id == sr.seeker_id or user.id == sr.selected_karigor_id)
            )
        )
        if can_view_exact and sr.address:
            return sr.address
        parts = [p for p in [sr.area, sr.upazila, sr.district or sr.city] if p]
        return ', '.join(dict.fromkeys(parts))

    def get_karigor_avatar_url(self, obj):
        return _get_user_avatar_url(obj.karigor, self.context.get('request'))

    def get_karigor_category(self, obj):
        kp = getattr(obj.karigor, 'karigor_profile', None)
        return kp.service_category if kp else ''

    def get_conversation_id(self, obj):
        conv = Conversation.objects.filter(seeker_id=obj.seeker_id, karigor_id=obj.karigor_id).first()
        return conv.id if conv else None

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
