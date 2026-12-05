"""URL routing for messaging app."""

from django.urls import include, re_path

from core.utils import OptionalSlashRouter

from .views import ConversationViewSet

router = OptionalSlashRouter()
router.register(r'conversations', ConversationViewSet, basename='conversation')

urlpatterns = [
    re_path(r'^', include(router.urls)),
]
