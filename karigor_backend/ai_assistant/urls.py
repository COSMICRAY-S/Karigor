"""URL routing for AI assistant."""

from django.urls import include, re_path

from core.utils import OptionalSlashRouter

from .views import AIAssistView, AIConversationViewSet, AIStatusView

router = OptionalSlashRouter()
router.register(r'ai/conversations', AIConversationViewSet, basename='ai-conversation')

urlpatterns = [
    re_path(r'^ai/assist/?$', AIAssistView.as_view(), name='ai-assist'),
    re_path(r'^ai/status/?$', AIStatusView.as_view(), name='ai-status'),
    re_path(r'^', include(router.urls)),
]
