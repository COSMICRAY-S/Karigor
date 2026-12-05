"""URL routing for notifications."""

from django.urls import include, re_path

from core.utils import OptionalSlashRouter

from .views import NotificationViewSet

router = OptionalSlashRouter()
router.register(r'notifications', NotificationViewSet, basename='notification')

urlpatterns = [
    re_path(r'^', include(router.urls)),
]
