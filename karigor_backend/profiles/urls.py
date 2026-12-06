"""URL routing for categories, skills, profiles, locations, images, and providers."""

from django.urls import include, re_path

from core.utils import OptionalSlashRouter

from .views import (
    AdministrativeLocationsView,
    KarigorProfileMeView,
    ProfileImageViewSet,
    ProviderDetailView,
    ProviderListView,
    ProviderLocationUpdateView,
    ProviderProfileUpdateView,
    ProviderStatusUpdateView,
    ReverseGeocodeView,
    SeekerProfileMeView,
    ServiceCategoryViewSet,
    SkillViewSet,
    UserLocationViewSet,
)

router = OptionalSlashRouter()
router.register(r'categories', ServiceCategoryViewSet, basename='category')
router.register(r'skills', SkillViewSet, basename='skill')
router.register(r'locations', UserLocationViewSet, basename='location')
router.register(r'profile-images', ProfileImageViewSet, basename='profile-image')

urlpatterns = [
    re_path(r'^locations/administrative/?$', AdministrativeLocationsView.as_view(), name='location-administrative'),
    re_path(r'^locations/reverse-geocode/?$', ReverseGeocodeView.as_view(), name='location-reverse-geocode'),
    re_path(r'^profiles/seeker/me/?$', SeekerProfileMeView.as_view(), name='seeker-profile-me'),
    re_path(r'^profiles/karigor/me/?$', KarigorProfileMeView.as_view(), name='karigor-profile-me'),
    re_path(r'^providers/?$', ProviderListView.as_view(), name='provider-list'),
    re_path(r'^providers/status/?$', ProviderStatusUpdateView.as_view(), name='provider-status'),
    re_path(r'^providers/location/?$', ProviderLocationUpdateView.as_view(), name='provider-location'),
    re_path(r'^providers/profile/?$', ProviderProfileUpdateView.as_view(), name='provider-profile'),
    re_path(r'^providers/(?P<provider_id>\d+)/?$', ProviderDetailView.as_view(), name='provider-detail'),
    re_path(r'^', include(router.urls)),
]
