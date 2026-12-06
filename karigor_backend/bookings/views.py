"""API views for service requests, applications, booking requests, bookings, reviews, and legacy /api/jobs."""

from decimal import Decimal
import math

from django.db.models import Q
from django.shortcuts import get_object_or_404
from rest_framework import generics, permissions, status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.parsers import FormParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.models import User
from core.pagination import paginate_or_list
from core.utils import haversine_km
from profiles.services import ProfileService

from .models import (
    Booking,
    BookingRequest,
    Review,
    ServiceApplication,
    ServiceRequest,
    ServiceRequestImage,
)
from .serializers import (
    BookingRequestCreateSerializer,
    BookingRequestSerializer,
    BookingSerializer,
    ReviewCreateSerializer,
    ReviewSerializer,
    ServiceApplicationCreateSerializer,
    ServiceApplicationSerializer,
    ServiceRequestImageSerializer,
    ServiceRequestSerializer,
)
from .services import BookingService, sqlite_accept_guard


class ServiceRequestViewSet(viewsets.ModelViewSet):
    """CRUD, search/filtering, image upload, applications, and workflow transitions for ServiceRequests."""

    serializer_class = ServiceRequestSerializer
    permission_classes = [permissions.IsAuthenticated]
    search_fields = ['title', 'description', 'address', 'city', 'area', 'required_skill_name']
    ordering_fields = ['created_at', 'budget_amount', 'status']

    def get_queryset(self):
        user = self.request.user
        qs = ServiceRequest.objects.select_related(
            'seeker',
            'seeker__seeker_profile',
            'category',
            'required_skill',
            'target_karigor',
            'selected_karigor',
        ).prefetch_related(
            'images',
            'applications',
            'bookings',
            'seeker__profile_images',
            'selected_karigor__profile_images',
        )

        if user.is_staff or self.action != 'list':
            return qs

        mine = self.request.query_params.get('mine', '').lower() in ('true', '1')
        if mine:
            return qs.filter(seeker=user)

        if user.role == 'karigor':
            return qs.filter(
                Q(status__in=['open', 'pending'], is_archived=False)
                | Q(target_karigor=user)
                | Q(selected_karigor=user)
                | Q(applications__karigor=user)
                | Q(seeker=user)
            ).distinct()

        return qs.filter(seeker=user)

    def filter_queryset(self, queryset):
        queryset = super().filter_queryset(queryset)
        params = self.request.query_params

        status_param = params.get('status')
        if status_param:
            statuses = [s.strip().lower() for s in status_param.split(',') if s.strip()]
            if statuses:
                queryset = queryset.filter(status__in=statuses)

        is_archived = params.get('is_archived')
        if is_archived is not None and is_archived.lower() in ('true', '1', 'false', '0'):
            queryset = queryset.filter(is_archived=is_archived.lower() in ('true', '1'))

        category = params.get('category')
        if category and category.strip() not in ('', 'সব', 'সব ধরন', 'all', 'All'):
            cat_str = category.strip()
            if cat_str.isdigit():
                queryset = queryset.filter(category_id=int(cat_str))
            else:
                resolved = ProfileService.resolve_category(cat_str)
                if resolved:
                    queryset = queryset.filter(category=resolved)
                else:
                    queryset = queryset.filter(
                        Q(category__slug__iexact=cat_str)
                        | Q(category__name_en__icontains=cat_str)
                        | Q(category__name_bn__icontains=cat_str)
                    )

        skill = params.get('skill')
        if skill and skill.strip():
            s = skill.strip()
            if s.isdigit():
                queryset = queryset.filter(required_skill_id=int(s))
            else:
                queryset = queryset.filter(
                    Q(required_skill__slug__iexact=s)
                    | Q(required_skill__name_en__icontains=s)
                    | Q(required_skill__name_bn__icontains=s)
                    | Q(required_skill_name__icontains=s)
                )

        location = params.get('location')
        if location and location.strip():
            loc = location.strip()
            queryset = queryset.filter(
                Q(division__icontains=loc)
                | Q(district__icontains=loc)
                | Q(upazila__icontains=loc)
                | Q(address__icontains=loc)
                | Q(city__icontains=loc)
                | Q(area__icontains=loc)
            )

        division = params.get('division')
        if division and division.strip():
            queryset = queryset.filter(division__iexact=division.strip())

        district = params.get('district')
        if district and district.strip():
            d = district.strip()
            queryset = queryset.filter(Q(district__iexact=d) | Q(city__iexact=d))

        upazila = params.get('upazila')
        if upazila and upazila.strip():
            u = upazila.strip()
            queryset = queryset.filter(Q(upazila__iexact=u) | Q(area__icontains=u))

        area = params.get('area')
        if area and area.strip():
            queryset = queryset.filter(area__icontains=area.strip())

        min_budget = params.get('min_budget')
        if min_budget:
            try:
                queryset = queryset.filter(budget_amount__gte=Decimal(min_budget))
            except Exception:
                pass

        return queryset

    def list(self, request, *args, **kwargs):
        queryset = self.filter_queryset(self.get_queryset())
        lat_raw = request.query_params.get('lat')
        lng_raw = request.query_params.get('lng')
        radius_raw = request.query_params.get('radius')

        if lat_raw is not None and lng_raw is not None:
            try:
                lat = float(lat_raw)
                lng = float(lng_raw)
                radius = float(radius_raw) if radius_raw is not None else None
            except (TypeError, ValueError):
                raise ValidationError({'location': 'Invalid lat/lng/radius query parameters.'})
            if not (-90.0 <= lat <= 90.0) or not (-180.0 <= lng <= 180.0):
                raise ValidationError({'location': 'Coordinates out of valid range.'})
            if radius is not None:
                if radius <= 0 or radius > 500:
                    raise ValidationError({'location': 'Radius must be between 0 and 500 km.'})
                lat_delta = radius / 111.0
                cos_lat = max(0.01, abs(math.cos(math.radians(lat))))
                lng_delta = radius / (111.0 * cos_lat)
                queryset = queryset.filter(
                    latitude__isnull=False,
                    longitude__isnull=False,
                    latitude__range=(lat - lat_delta, lat + lat_delta),
                    longitude__range=(lng - lng_delta, lng + lng_delta),
                )

            items = list(queryset)
            for sr in items:
                if sr.latitude is not None and sr.longitude is not None:
                    sr._computed_distance = haversine_km(lat, lng, sr.latitude, sr.longitude)
                else:
                    sr._computed_distance = None

            if radius is not None:
                items = [
                    sr for sr in items if sr._computed_distance is not None and sr._computed_distance <= radius
                ]
            if (request.query_params.get('sort') or '').lower() == 'distance':
                items.sort(
                    key=lambda sr: (
                        sr._computed_distance is None,
                        sr._computed_distance if sr._computed_distance is not None else 0.0,
                    )
                )
            return paginate_or_list(self, items, self.get_serializer_class())

        return super().list(request, *args, **kwargs)

    def retrieve(self, request, *args, **kwargs):
        sr = self.get_object()
        user = request.user
        is_owner = sr.seeker_id == user.id
        is_selected = sr.selected_karigor_id == user.id
        is_applicant = sr.applications.filter(karigor=user).exists()
        is_open_for_karigor = user.role == 'karigor' and sr.status in ('open', 'pending') and not sr.is_archived
        if not (user.is_staff or is_owner or is_selected or is_applicant or is_open_for_karigor):
            raise PermissionDenied('You do not have permission to view this service request.')
        return Response(self.get_serializer(sr).data)

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        address = data.get('address') or str(request.data.get('location', ''))
        sr = BookingService.create_service_request(
            seeker=request.user,
            description=data['description'],
            title=data.get('title', ''),
            category=data.get('category'),
            required_skill=data.get('required_skill'),
            required_skill_name=data.get('required_skill_name', ''),
            target_karigor=data.get('target_karigor'),
            address=address,
            division=data.get('division', ''),
            district=data.get('district', ''),
            upazila=data.get('upazila', ''),
            city=data.get('city', ''),
            area=data.get('area', ''),
            latitude=data.get('latitude'),
            longitude=data.get('longitude'),
            budget_amount=data.get('budget_amount', Decimal('0.00')),
            preferred_time=data.get('preferred_time'),
        )
        return Response(self.get_serializer(sr).data, status=status.HTTP_201_CREATED)

    def update(self, request, *args, **kwargs):
        partial = kwargs.pop('partial', False)
        instance = self.get_object()
        serializer = self.get_serializer(instance, data=request.data, partial=partial)
        serializer.is_valid(raise_exception=True)
        data = dict(serializer.validated_data)
        if 'address' not in data and 'location' in request.data:
            data['address'] = str(request.data.get('location', ''))
        sr = BookingService.update_service_request(
            service_request=instance, actor=request.user, data=data
        )
        return Response(self.get_serializer(sr).data)

    def destroy(self, request, *args, **kwargs):
        sr = self.get_object()
        BookingService.delete_service_request(service_request=sr, actor=request.user)
        return Response(status=status.HTTP_204_NO_CONTENT)

    @action(
        detail=True,
        methods=['post'],
        url_path='images',
        parser_classes=[MultiPartParser, FormParser],
    )
    def upload_image(self, request, pk=None):
        sr = self.get_object()
        if sr.seeker_id != request.user.id and not request.user.is_staff:
            raise PermissionDenied('Only the request owner can attach images.')
        if sr.status not in ('open', 'pending'):
            raise ValidationError({'status': 'Images can only be added while the request is open.'})
        serializer = ServiceRequestImageSerializer(data=request.data, context={'request': request})
        serializer.is_valid(raise_exception=True)
        img = serializer.save(service_request=sr)
        return Response(
            ServiceRequestImageSerializer(img, context={'request': request}).data,
            status=status.HTTP_201_CREATED,
        )

    @action(
        detail=True,
        methods=['delete'],
        url_path=r'images/(?P<image_id>\d+)',
    )
    def delete_image(self, request, pk=None, image_id=None):
        sr = self.get_object()
        if sr.seeker_id != request.user.id and not request.user.is_staff:
            raise PermissionDenied('Only the request owner can remove images.')
        if sr.status not in ('open', 'pending'):
            raise ValidationError({'status': 'Images can only be removed while the request is open.'})
        img = get_object_or_404(ServiceRequestImage, pk=image_id, service_request=sr)
        img.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)

    @action(detail=True, methods=['get'])
    def applications(self, request, pk=None):
        sr = self.get_object()
        if sr.seeker_id != request.user.id and not request.user.is_staff:
            raise PermissionDenied('Only the owner of this service request can view all applicants.')
        qs = (
            ServiceApplication.objects.select_related('karigor', 'karigor__karigor_profile', 'service_request', 'booking')
            .prefetch_related('karigor__profile_images')
            .filter(service_request=sr)
            .order_by('-created_at')
        )
        return paginate_or_list(self, qs, ServiceApplicationSerializer, context={'request': request})

    @action(detail=True, methods=['post'])
    def apply(self, request, pk=None):
        sr = self.get_object()
        serializer = ServiceApplicationCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        app = BookingService.apply_to_service_request(
            service_request=sr,
            karigor=request.user,
            proposed_amount=data.get('proposed_amount'),
            message=data.get('message', ''),
            estimated_duration=data.get('estimated_duration', ''),
        )
        return Response(
            ServiceApplicationSerializer(app, context={'request': request}).data,
            status=status.HTTP_201_CREATED,
        )

    @action(detail=True, methods=['post'])
    def start(self, request, pk=None):
        sr = BookingService.transition_service_request(
            service_request=self.get_object(), actor=request.user, target_status='in_progress'
        )
        return Response(self.get_serializer(sr).data)

    @action(detail=True, methods=['post'])
    def complete(self, request, pk=None):
        sr = BookingService.transition_service_request(
            service_request=self.get_object(), actor=request.user, target_status='completed'
        )
        return Response(self.get_serializer(sr).data)

    @action(detail=True, methods=['post'])
    def cancel(self, request, pk=None):
        sr = BookingService.transition_service_request(
            service_request=self.get_object(), actor=request.user, target_status='cancelled'
        )
        return Response(self.get_serializer(sr).data)

    @action(detail=True, methods=['post'])
    def archive(self, request, pk=None):
        sr = BookingService.archive_service_request(
            service_request=self.get_object(), actor=request.user, archived=True
        )
        return Response(self.get_serializer(sr).data)

    @action(detail=True, methods=['post'])
    def unarchive(self, request, pk=None):
        sr = BookingService.archive_service_request(
            service_request=self.get_object(), actor=request.user, archived=False
        )
        return Response(self.get_serializer(sr).data)


class ServiceApplicationViewSet(viewsets.ModelViewSet):
    """Manage Karigor applications on open ServiceRequests and atomic Seeker acceptance."""

    serializer_class = ServiceApplicationSerializer
    permission_classes = [permissions.IsAuthenticated]
    filterset_fields = ['status', 'service_request', 'karigor']
    ordering_fields = ['created_at', 'proposed_amount', 'status']
    http_method_names = ['get', 'post', 'head', 'options']

    def get_queryset(self):
        user = self.request.user
        qs = ServiceApplication.objects.select_related(
            'service_request',
            'service_request__seeker',
            'karigor',
            'karigor__karigor_profile',
            'booking',
        ).prefetch_related('karigor__profile_images')

        if user.is_staff or self.action != 'list':
            return qs

        return qs.filter(Q(karigor=user) | Q(service_request__seeker=user)).distinct()

    def retrieve(self, request, *args, **kwargs):
        app = self.get_object()
        if (
            request.user.id not in (app.karigor_id, app.service_request.seeker_id)
            and not request.user.is_staff
        ):
            raise PermissionDenied('You do not have permission to view this application.')
        return Response(self.get_serializer(app).data)

    def create(self, request, *args, **kwargs):
        serializer = ServiceApplicationCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        sr_id = data.get('service_request')
        if not sr_id:
            raise ValidationError({'service_request': 'service_request is required.'})
        sr = get_object_or_404(ServiceRequest, pk=sr_id)
        app = BookingService.apply_to_service_request(
            service_request=sr,
            karigor=request.user,
            proposed_amount=data.get('proposed_amount'),
            message=data.get('message', ''),
            estimated_duration=data.get('estimated_duration', ''),
        )
        return Response(self.get_serializer(app).data, status=status.HTTP_201_CREATED)

    @action(detail=True, methods=['post'])
    def accept(self, request, pk=None):
        with sqlite_accept_guard():
            app = self.get_object()
            sr, updated_app, booking = BookingService.accept_service_application(
                application=app,
                actor=request.user,
                scheduled_at=request.data.get('scheduled_at'),
                notes=str(request.data.get('notes', '')),
            )
            return Response(
                {
                    'message': 'Karigor selected and booking confirmed.',
                    'application': self.get_serializer(updated_app).data,
                    'service_request': ServiceRequestSerializer(sr, context={'request': request}).data,
                    'booking': BookingSerializer(booking, context={'request': request}).data,
                }
            )

    @action(detail=True, methods=['post'])
    def reject(self, request, pk=None):
        app = BookingService.reject_service_application(
            application=self.get_object(), actor=request.user
        )
        return Response(self.get_serializer(app).data)

    @action(detail=True, methods=['post'])
    def cancel(self, request, pk=None):
        app = BookingService.cancel_service_application(
            application=self.get_object(), actor=request.user
        )
        return Response(self.get_serializer(app).data)


class BookingRequestViewSet(viewsets.ModelViewSet):
    """Manage direct BookingRequests with strict participant authorization and transitions."""

    serializer_class = BookingRequestSerializer
    permission_classes = [permissions.IsAuthenticated]
    filterset_fields = ['status', 'seeker', 'karigor']
    search_fields = ['description', 'location']
    ordering_fields = ['created_at', 'proposed_amount', 'status']
    http_method_names = ['get', 'post', 'head', 'options']

    def get_queryset(self):
        user = self.request.user
        qs = BookingRequest.objects.select_related('seeker', 'karigor', 'booking', 'service_request')
        if user.is_staff:
            return qs
        return qs.filter(Q(seeker=user) | Q(karigor=user))

    def create(self, request, *args, **kwargs):
        return _create_booking_request_response(request)

    @action(detail=True, methods=['post'])
    def accept(self, request, pk=None):
        br = BookingService.transition_booking_request(
            booking_request=self.get_object(),
            actor=request.user,
            target_status='accepted',
            scheduled_at=request.data.get('scheduled_at'),
        )
        return Response(self.get_serializer(br).data)

    @action(detail=True, methods=['post'])
    def reject(self, request, pk=None):
        br = BookingService.transition_booking_request(
            booking_request=self.get_object(),
            actor=request.user,
            target_status='rejected',
            reason=str(request.data.get('reason', '')),
        )
        return Response(self.get_serializer(br).data)

    @action(detail=True, methods=['post'])
    def cancel(self, request, pk=None):
        br = BookingService.transition_booking_request(
            booking_request=self.get_object(),
            actor=request.user,
            target_status='cancelled',
            reason=str(request.data.get('reason', '')),
        )
        return Response(self.get_serializer(br).data)

    @action(detail=True, methods=['post'])
    def complete(self, request, pk=None):
        br = BookingService.transition_booking_request(
            booking_request=self.get_object(),
            actor=request.user,
            target_status='completed',
        )
        return Response(self.get_serializer(br).data)


class BookingViewSet(viewsets.ReadOnlyModelViewSet):
    """Inspect and advance confirmed Bookings."""

    serializer_class = BookingSerializer
    permission_classes = [permissions.IsAuthenticated]
    filterset_fields = ['status', 'seeker', 'karigor']
    search_fields = ['location', 'notes']
    ordering_fields = ['created_at', 'scheduled_at', 'agreed_amount']

    def get_queryset(self):
        user = self.request.user
        qs = Booking.objects.select_related(
            'seeker',
            'karigor',
            'karigor__karigor_profile',
            'booking_request',
            'application',
            'service_request',
        ).prefetch_related('seeker__profile_images', 'karigor__profile_images')
        if user.is_staff:
            return qs
        return qs.filter(Q(seeker=user) | Q(karigor=user))

    @action(detail=True, methods=['post'])
    def start(self, request, pk=None):
        bk = BookingService.transition_booking(
            booking=self.get_object(), actor=request.user, target_status='in_progress'
        )
        return Response(self.get_serializer(bk).data)

    @action(detail=True, methods=['post'])
    def complete(self, request, pk=None):
        bk = BookingService.transition_booking(
            booking=self.get_object(), actor=request.user, target_status='completed'
        )
        return Response(self.get_serializer(bk).data)

    @action(detail=True, methods=['post'])
    def cancel(self, request, pk=None):
        bk = BookingService.transition_booking(
            booking=self.get_object(), actor=request.user, target_status='cancelled'
        )
        return Response(self.get_serializer(bk).data)

    @action(detail=True, methods=['post'])
    def review(self, request, pk=None):
        bk = self.get_object()
        serializer = ReviewCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        rev = BookingService.submit_review(
            seeker=request.user,
            karigor=bk.karigor,
            rating=serializer.validated_data['rating'],
            comment=serializer.validated_data['comment'],
            booking=bk,
        )
        return Response(ReviewSerializer(rev).data, status=status.HTTP_201_CREATED)


def _create_booking_request_response(request) -> Response:
    serializer = BookingRequestCreateSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    data = serializer.validated_data

    req_seeker_id = data.get('seeker_id')
    if req_seeker_id is not None and req_seeker_id != request.user.id and not request.user.is_staff:
        raise PermissionDenied('আপনি অন্য ব্যবহারকারীর নামে কাজের অনুরোধ পাঠাতে পারবেন না')

    seeker = request.user
    if req_seeker_id is not None and request.user.is_staff:
        seeker = get_object_or_404(User, pk=req_seeker_id)

    karigor = get_object_or_404(User, pk=data['karigor_id'])
    sr = None
    if data.get('service_request'):
        sr = get_object_or_404(ServiceRequest, pk=data['service_request'])

    amount = data.get('proposed_amount')
    if amount is None:
        amount = data.get('amount', Decimal('0.00'))

    br = BookingService.create_booking_request(
        seeker=seeker,
        karigor=karigor,
        description=data['description'],
        location=data.get('location', ''),
        proposed_amount=amount,
        latitude=data.get('latitude'),
        longitude=data.get('longitude'),
        service_request=sr,
    )
    return Response(BookingRequestSerializer(br).data, status=status.HTTP_201_CREATED)


# ─── LEGACY /api/jobs & /api/providers/<id>/reviews COMPATIBILITY ────────────


class LegacyJobCreateView(APIView):
    """POST /api/jobs — authenticated creation of BookingRequest."""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        return _create_booking_request_response(request)


class LegacyKarigorJobsView(generics.ListAPIView):
    """GET /api/jobs/karigor/<id> — authenticated Karigor's incoming jobs."""

    serializer_class = BookingRequestSerializer
    permission_classes = [permissions.IsAuthenticated]

    def list(self, request, karigor_id: int):
        if karigor_id != request.user.id and not request.user.is_staff:
            raise PermissionDenied('অন্য কারিগরের কাজের তালিকা দেখার অনুমতি নেই')
        qs = (
            BookingRequest.objects.select_related('seeker', 'karigor', 'booking')
            .filter(karigor_id=karigor_id)
            .order_by('-created_at')
        )
        status_filter = request.query_params.get('status')
        if status_filter:
            qs = qs.filter(status=status_filter)
        return paginate_or_list(self, qs, self.get_serializer_class())


class LegacySeekerJobsView(generics.ListAPIView):
    """GET /api/jobs/seeker/<id> — authenticated Seeker's sent jobs."""

    serializer_class = BookingRequestSerializer
    permission_classes = [permissions.IsAuthenticated]

    def list(self, request, seeker_id: int):
        if seeker_id != request.user.id and not request.user.is_staff:
            raise PermissionDenied('অন্য ব্যবহারকারীর কাজের তালিকা দেখার অনুমতি নেই')
        qs = (
            BookingRequest.objects.select_related('seeker', 'karigor', 'booking')
            .filter(seeker_id=seeker_id)
            .order_by('-created_at')
        )
        status_filter = request.query_params.get('status')
        if status_filter:
            qs = qs.filter(status=status_filter)
        return paginate_or_list(self, qs, self.get_serializer_class())


class LegacyJobStatusUpdateView(APIView):
    """PUT/PATCH /api/jobs/<id>/status — authenticated status transition."""

    permission_classes = [permissions.IsAuthenticated]

    def put(self, request, job_id: int):
        return self._update(request, job_id)

    def patch(self, request, job_id: int):
        return self._update(request, job_id)

    def _update(self, request, job_id: int):
        br = get_object_or_404(BookingRequest, pk=job_id)
        target_status = request.data.get('status')
        if not target_status:
            raise ValidationError({'status': 'status is required.'})
        br = BookingService.transition_booking_request(
            booking_request=br,
            actor=request.user,
            target_status=str(target_status).strip().lower(),
            reason=str(request.data.get('reason', '')),
        )
        return Response(BookingRequestSerializer(br).data)


class ProviderReviewsView(generics.ListCreateAPIView):
    """GET/POST /api/providers/<id>/reviews — public read, authenticated completed-booking write."""

    serializer_class = ReviewSerializer

    def get_permissions(self):
        if self.request.method == 'GET':
            return [permissions.AllowAny()]
        return [permissions.IsAuthenticated()]

    def list(self, request, provider_id: int):
        qs = (
            Review.objects.select_related('seeker', 'karigor')
            .filter(karigor_id=provider_id)
            .order_by('-created_at')
        )
        return paginate_or_list(self, qs, self.get_serializer_class())

    def create(self, request, provider_id: int):
        karigor = get_object_or_404(User, pk=provider_id)
        serializer = ReviewCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        req_seeker_id = data.get('seeker_id')
        if req_seeker_id is not None and req_seeker_id != request.user.id and not request.user.is_staff:
            raise PermissionDenied('আপনি অন্য ব্যবহারকারীর নামে রিভিউ দিতে পারবেন না')

        booking = None
        if data.get('booking_id'):
            booking = get_object_or_404(Booking, pk=data['booking_id'])

        rev = BookingService.submit_review(
            seeker=request.user,
            karigor=karigor,
            rating=data['rating'],
            comment=data['comment'],
            booking=booking,
        )
        return Response(
            {
                'message': 'রিভিউ সফলভাবে যোগ করা হয়েছে',
                'review': ReviewSerializer(rev).data,
            },
            status=status.HTTP_201_CREATED,
        )
