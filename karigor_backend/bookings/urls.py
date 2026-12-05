"""URL routing for service requests, booking requests, bookings, reviews, and legacy jobs."""

from django.urls import include, re_path

from core.utils import OptionalSlashRouter

from .views import (
    BookingRequestViewSet,
    BookingViewSet,
    LegacyJobCreateView,
    LegacyJobStatusUpdateView,
    LegacyKarigorJobsView,
    LegacySeekerJobsView,
    ProviderReviewsView,
    ServiceApplicationViewSet,
    ServiceRequestViewSet,
)

router = OptionalSlashRouter()
router.register(r'service-requests', ServiceRequestViewSet, basename='service-request')
router.register(r'service-applications', ServiceApplicationViewSet, basename='service-application')
router.register(r'booking-requests', BookingRequestViewSet, basename='booking-request')
router.register(r'bookings', BookingViewSet, basename='booking')

urlpatterns = [
    # Legacy compatible routes
    re_path(r'^jobs/?$', LegacyJobCreateView.as_view(), name='legacy-job-create'),
    re_path(
        r'^jobs/karigor/(?P<karigor_id>\d+)/?$',
        LegacyKarigorJobsView.as_view(),
        name='legacy-karigor-jobs',
    ),
    re_path(
        r'^jobs/seeker/(?P<seeker_id>\d+)/?$',
        LegacySeekerJobsView.as_view(),
        name='legacy-seeker-jobs',
    ),
    re_path(
        r'^jobs/(?P<job_id>\d+)/status/?$',
        LegacyJobStatusUpdateView.as_view(),
        name='legacy-job-status',
    ),
    re_path(
        r'^providers/(?P<provider_id>\d+)/reviews/?$',
        ProviderReviewsView.as_view(),
        name='provider-reviews',
    ),
    re_path(r'^', include(router.urls)),
]
