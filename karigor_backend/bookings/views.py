"""API views for service requests, booking requests, bookings, reviews, and legacy /api/jobs."""

from decimal import Decimal

from django.db.models import Q
from django.shortcuts import get_object_or_404
from rest_framework import generics, permissions, status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.models import User
from core.pagination import paginate_or_list

from .models import Booking, BookingRequest, Review, ServiceRequest
from .serializers import (
    BookingRequestCreateSerializer,
    BookingRequestSerializer,
    BookingSerializer,
    ReviewCreateSerializer,
    ReviewSerializer,
    ServiceRequestSerializer,
)
from .services import BookingService


class ServiceRequestViewSet(viewsets.ModelViewSet):
    """CRUD & cancellation for Seeker ServiceRequests."""

    serializer_class = ServiceRequestSerializer
    permission_classes = [permissions.IsAuthenticated]
    filterset_fields = ['status', 'category']
    search_fields = ['title', 'description', 'address']
    ordering_fields = ['created_at', 'budget_amount']

    def get_queryset(self):
        user = self.request.user
        qs = ServiceRequest.objects.select_related('seeker', 'category', 'target_karigor')
        if user.is_staff:
            return qs
        if user.role == 'karigor':
            return qs.filter(Q(status='open') | Q(target_karigor=user) | Q(seeker=user))
        return qs.filter(seeker=user)

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        sr = BookingService.create_service_request(
            seeker=request.user,
            description=data['description'],
            title=data.get('title', ''),
            category=data.get('category'),
            target_karigor=data.get('target_karigor'),
            address=data.get('address', ''),
            latitude=data.get('latitude'),
            longitude=data.get('longitude'),
            budget_amount=data.get('budget_amount', Decimal('0.00')),
            preferred_time=data.get('preferred_time'),
        )
        return Response(self.get_serializer(sr).data, status=status.HTTP_201_CREATED)

    def perform_update(self, serializer):
        obj = self.get_object()
        if obj.seeker_id != self.request.user.id and not self.request.user.is_staff:
            raise PermissionDenied('Only the seeker who created this request can edit it.')
        serializer.save()

    @action(detail=True, methods=['post'])
    def cancel(self, request, pk=None):
        sr = self.get_object()
        if sr.seeker_id != request.user.id and not request.user.is_staff:
            raise PermissionDenied('Only the creator can cancel this service request.')
        if sr.status in ('completed', 'cancelled'):
            raise ValidationError({'status': f'Cannot cancel request in "{sr.status}" state.'})
        sr.status = 'cancelled'
        sr.save(update_fields=['status', 'updated_at'])
        return Response(self.get_serializer(sr).data)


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
        qs = Booking.objects.select_related('seeker', 'karigor', 'booking_request', 'service_request')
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
