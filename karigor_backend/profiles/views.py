"""API views for categories, skills, profiles, locations, images, and providers."""

from django.shortcuts import get_object_or_404
from rest_framework import generics, permissions, status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.parsers import FormParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.views import APIView

from core.pagination import paginate_or_list
from core.permissions import IsOwner

from .bangladesh_locations import (
    ReverseGeocodeError,
    get_administrative_tree,
    reverse_geocode_coordinates,
)
from .models import (
    KarigorProfile,
    ProfileImage,
    SeekerProfile,
    ServiceCategory,
    Skill,
    UserLocation,
)
from .serializers import (
    KarigorOwnerSerializer,
    KarigorProfileUpdateSerializer,
    ProfileImageSerializer,
    ProviderPublicSerializer,
    SeekerProfileSerializer,
    ServiceCategorySerializer,
    SkillSerializer,
    UserLocationSerializer,
)
from .services import ProfileService


class ServiceCategoryViewSet(viewsets.ReadOnlyModelViewSet):
    """Public list/retrieve of canonical service categories."""

    queryset = ServiceCategory.objects.filter(is_active=True)
    serializer_class = ServiceCategorySerializer
    permission_classes = [permissions.AllowAny]
    search_fields = ['name_en', 'name_bn', 'slug', 'description']
    ordering_fields = ['sort_order', 'name_en']


class SkillViewSet(viewsets.ReadOnlyModelViewSet):
    """Public list/retrieve of trade skills filterable by category."""

    queryset = Skill.objects.filter(is_active=True).select_related('category')
    serializer_class = SkillSerializer
    permission_classes = [permissions.AllowAny]
    filterset_fields = ['category', 'category__slug']
    search_fields = ['name_en', 'name_bn', 'slug']
    ordering_fields = ['name_en']


class SeekerProfileMeView(generics.RetrieveUpdateAPIView):
    """GET/PATCH /api/profiles/seeker/me — authenticated seeker profile."""

    serializer_class = SeekerProfileSerializer
    permission_classes = [permissions.IsAuthenticated]

    def get_object(self):
        return ProfileService.ensure_profile_for_role(self.request.user, 'seeker')


class KarigorProfileMeView(APIView):
    """GET/PATCH /api/profiles/karigor/me — authenticated karigor profile."""

    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        kp = ProfileService.ensure_profile_for_role(request.user, 'karigor')
        return Response(KarigorOwnerSerializer(kp, context={'request': request}).data)

    def patch(self, request):
        kp = ProfileService.ensure_profile_for_role(request.user, 'karigor')
        serializer = KarigorProfileUpdateSerializer(kp, data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        kp = ProfileService.update_karigor_profile(kp, validated_data=serializer.validated_data)
        return Response(KarigorOwnerSerializer(kp, context={'request': request}).data)


class AdministrativeLocationsView(APIView):
    """GET /api/locations/administrative — public Bangladesh divisions, districts & upazilas."""

    permission_classes = [permissions.AllowAny]

    def get(self, request):
        tree = get_administrative_tree(
            division=request.query_params.get('division', ''),
            district=request.query_params.get('district', ''),
        )
        return Response(tree)


class ReverseGeocodeView(APIView):
    """POST /api/locations/reverse-geocode — resolve coordinates without saving until user confirms."""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        lat_raw = request.data.get('latitude')
        lng_raw = request.data.get('longitude')
        if lat_raw is None or lng_raw is None:
            raise ValidationError({'location': 'latitude and longitude are required.'})
        try:
            lat = float(lat_raw)
            lng = float(lng_raw)
        except (TypeError, ValueError):
            raise ValidationError({'location': 'latitude and longitude must be valid numbers.'})

        try:
            resolved = reverse_geocode_coordinates(lat, lng)
        except ReverseGeocodeError as exc:
            return Response(
                {'error': {'code': exc.code, 'message': str(exc)}, 'detail': str(exc)},
                status=exc.status_code,
            )
        return Response(resolved, status=status.HTTP_200_OK)


class UserLocationViewSet(viewsets.ModelViewSet):
    """CRUD /api/locations/ — authenticated user's saved manual or GPS locations."""

    serializer_class = UserLocationSerializer
    permission_classes = [permissions.IsAuthenticated, IsOwner]
    filterset_fields = ['role_context', 'is_current', 'division', 'district', 'upazila']
    ordering_fields = ['created_at', 'is_current']

    def get_queryset(self):
        return UserLocation.objects.filter(user=self.request.user)

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        loc = ProfileService.update_user_location(
            request.user,
            latitude=data.get('latitude'),
            longitude=data.get('longitude'),
            role_context=data.get('role_context', 'shared'),
            division=data.get('division', ''),
            district=data.get('district', ''),
            upazila=data.get('upazila', ''),
            address=data.get('address', ''),
            city=data.get('city', ''),
            area=data.get('area', ''),
            label=data.get('label', 'Current'),
            is_gps_enabled=data.get('is_gps_enabled'),
            location_source=data.get('location_source'),
        )
        return Response(self.get_serializer(loc).data, status=status.HTTP_201_CREATED)

    def perform_update(self, serializer):
        loc = serializer.save()
        if loc.is_current:
            ProfileService.update_user_location(
                self.request.user,
                latitude=loc.latitude,
                longitude=loc.longitude,
                role_context=loc.role_context,
                division=loc.division,
                district=loc.district,
                upazila=loc.upazila,
                address=loc.address,
                city=loc.city,
                area=loc.area,
                label=loc.label,
                is_gps_enabled=loc.is_gps_enabled,
                location_source=loc.location_source,
            )

    @action(detail=False, methods=['get'], url_path='current')
    def current(self, request):
        loc = self.get_queryset().filter(is_current=True).order_by('-created_at').first()
        if not loc:
            return Response({'location': None}, status=status.HTTP_200_OK)
        return Response({'location': self.get_serializer(loc).data}, status=status.HTTP_200_OK)

    @action(detail=False, methods=['post'], url_path='clear-gps')
    def clear_gps(self, request):
        loc = ProfileService.clear_user_gps_coordinates(request.user)
        return Response(
            {
                'message': 'GPS coordinates cleared while keeping administrative location.',
                'location': self.get_serializer(loc).data if loc else None,
            },
            status=status.HTTP_200_OK,
        )


class ProfileImageViewSet(viewsets.ModelViewSet):
    """CRUD /api/profile-images/ — authenticated image upload and management."""

    serializer_class = ProfileImageSerializer
    permission_classes = [permissions.IsAuthenticated, IsOwner]
    parser_classes = [MultiPartParser, FormParser]
    filterset_fields = ['profile_type', 'is_primary']

    def get_queryset(self):
        return ProfileImage.objects.filter(user=self.request.user)

    def perform_create(self, serializer):
        img = serializer.save(user=self.request.user)
        if img.profile_type == 'karigor_portfolio':
            return
        if img.is_primary or not ProfileImage.objects.filter(
            user=self.request.user, profile_type=img.profile_type, is_primary=True
        ).exclude(pk=img.pk).exists():
            ProfileService.set_primary_image(img)

    @action(detail=True, methods=['post'], url_path='set-primary')
    def set_primary(self, request, pk=None):
        img = self.get_object()
        ProfileService.set_primary_image(img)
        return Response(self.get_serializer(img).data)

    @action(detail=False, methods=['delete'], url_path='remove-primary')
    def remove_primary(self, request):
        profile_type = request.query_params.get('profile_type')
        qs = self.get_queryset().exclude(profile_type='karigor_portfolio')
        if profile_type:
            qs = qs.filter(profile_type=profile_type)
        deleted_count, _ = qs.delete()
        return Response({'removed': deleted_count})


class ProviderListView(generics.ListAPIView):
    """GET /api/providers — search, filter, sort, geo-filter, and paginate providers."""

    serializer_class = ProviderPublicSerializer
    permission_classes = [permissions.AllowAny]

    def get_queryset(self):
        return (
            KarigorProfile.objects.select_related('user', 'primary_category')
            .prefetch_related('karigor_skills__skill', 'user__profile_images')
            .filter(user__is_active=True)
        )

    def list(self, request, *args, **kwargs):
        lat_raw = request.query_params.get('lat')
        lng_raw = request.query_params.get('lng')
        radius_raw = request.query_params.get('radius')

        lat = lng = radius = None
        if lat_raw is not None and lng_raw is not None:
            try:
                lat = float(lat_raw)
                lng = float(lng_raw)
                radius = float(radius_raw) if radius_raw is not None else 5.0
            except (TypeError, ValueError):
                raise ValidationError({'location': 'Invalid lat/lng/radius query parameters.'})
            if not (-90.0 <= lat <= 90.0) or not (-180.0 <= lng <= 180.0) or radius <= 0 or radius > 500:
                raise ValidationError({'location': 'Coordinates or radius out of allowed range.'})

        providers = ProfileService.filter_and_sort_providers(
            self.get_queryset(),
            category=request.query_params.get('category'),
            search=request.query_params.get('search') or request.query_params.get('q'),
            skill=request.query_params.get('skill'),
            location=request.query_params.get('location'),
            division=request.query_params.get('division'),
            district=request.query_params.get('district'),
            upazila=request.query_params.get('upazila'),
            area=request.query_params.get('area'),
            is_online=request.query_params.get('is_online'),
            is_verified=request.query_params.get('is_verified'),
            min_rating=request.query_params.get('min_rating'),
            max_rate=request.query_params.get('max_rate'),
            min_experience=request.query_params.get('min_experience'),
            lat=lat,
            lng=lng,
            radius_km=radius,
            sort=request.query_params.get('sort') or request.query_params.get('ordering'),
        )
        return paginate_or_list(self, providers, self.get_serializer_class())


class ProviderDetailView(APIView):
    """GET /api/providers/<id> — public profile lookup by Karigor user ID."""

    permission_classes = [permissions.AllowAny]

    def get(self, request, provider_id: int):
        kp = get_object_or_404(
            KarigorProfile.objects.select_related('user', 'primary_category').prefetch_related(
                'karigor_skills__skill', 'user__profile_images'
            ),
            user_id=provider_id,
            user__is_active=True,
        )
        return Response(ProviderPublicSerializer(kp, context={'request': request}).data)


def _assert_karigor_ownership(request, provider_id_raw) -> KarigorProfile:
    target_id = provider_id_raw if provider_id_raw is not None else request.user.id
    try:
        target_id = int(target_id)
    except (TypeError, ValueError):
        raise ValidationError({'provider_id': 'Valid provider_id is required.'})

    if target_id != request.user.id and not request.user.is_staff:
        raise PermissionDenied('You cannot modify another provider profile.')

    return ProfileService.ensure_profile_for_role(request.user, 'karigor')


class ProviderStatusUpdateView(APIView):
    """PUT/PATCH /api/providers/status — authenticated Karigor online toggle."""

    permission_classes = [permissions.IsAuthenticated]

    def put(self, request):
        return self._update(request)

    def patch(self, request):
        return self._update(request)

    def _update(self, request):
        if 'is_online' not in request.data:
            raise ValidationError({'is_online': 'is_online is required.'})
        kp = _assert_karigor_ownership(request, request.data.get('provider_id'))
        raw_val = request.data.get('is_online')
        if isinstance(raw_val, str):
            is_online = raw_val.strip().lower() in ('true', '1', 'yes')
        else:
            is_online = bool(raw_val)
        kp.is_online = is_online
        kp.save(update_fields=['is_online', 'updated_at'])
        return Response({
            'message': 'অনলাইন স্ট্যাটাস আপডেট করা হয়েছে',
            'is_online': kp.is_online,
        })


class ProviderLocationUpdateView(APIView):
    """PUT/PATCH /api/providers/location — authenticated Karigor GPS update."""

    permission_classes = [permissions.IsAuthenticated]

    def put(self, request):
        return self._update(request)

    def patch(self, request):
        return self._update(request)

    def _update(self, request):
        lat_raw = request.data.get('latitude')
        lng_raw = request.data.get('longitude')
        if lat_raw is None or lng_raw is None:
            raise ValidationError({'location': 'latitude and longitude are required.'})
        try:
            lat = float(lat_raw)
            lng = float(lng_raw)
        except (TypeError, ValueError):
            raise ValidationError({'location': 'latitude and longitude must be numbers.'})
        if not (-90.0 <= lat <= 90.0) or not (-180.0 <= lng <= 180.0):
            raise ValidationError({'location': 'latitude and longitude out of valid range.'})

        _assert_karigor_ownership(request, request.data.get('provider_id'))
        loc = ProfileService.update_user_location(
            request.user,
            latitude=lat,
            longitude=lng,
            role_context='karigor',
            division=str(request.data.get('division', '')),
            district=str(request.data.get('district', '')),
            upazila=str(request.data.get('upazila', '')),
            address=str(request.data.get('address', '')),
            city=str(request.data.get('city', '')),
            area=str(request.data.get('area', '')),
            location_source=str(request.data.get('location_source', 'gps')),
        )
        return Response({
            'message': 'অবস্থান সফলভাবে আপডেট করা হয়েছে',
            'location': {
                'user_id': request.user.id,
                'latitude': loc.latitude,
                'longitude': loc.longitude,
            },
        })


class ProviderProfileUpdateView(APIView):
    """PUT/PATCH /api/providers/profile — authenticated Karigor category & bio update."""

    permission_classes = [permissions.IsAuthenticated]

    def put(self, request):
        return self._update(request)

    def patch(self, request):
        return self._update(request)

    def _update(self, request):
        kp = _assert_karigor_ownership(request, request.data.get('provider_id'))
        serializer = KarigorProfileUpdateSerializer(kp, data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        kp = ProfileService.update_karigor_profile(kp, validated_data=serializer.validated_data)
        return Response({
            'message': 'প্রোফাইল সফলভাবে সংরক্ষিত হয়েছে',
            'profile': {
                'user_id': kp.user_id,
                'service_category': kp.service_category,
                'bio': kp.bio,
            },
        })
