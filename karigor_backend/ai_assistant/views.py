"""API views for persistent AI conversations and live provider recommendations."""

from rest_framework import permissions, status, viewsets
from rest_framework.decorators import action
from rest_framework.response import Response
from rest_framework.views import APIView

from core.permissions import IsOwner
from profiles.serializers import ProviderPublicSerializer

from .models import AIConversation
from .serializers import AIConversationSerializer, AIMessageSerializer
from .services import AIAssistantService


def _parse_geo(request):
    lat_raw = request.data.get('lat') or request.query_params.get('lat')
    lng_raw = request.data.get('lng') or request.query_params.get('lng')
    if lat_raw is not None and lng_raw is not None:
        try:
            return float(lat_raw), float(lng_raw)
        except (TypeError, ValueError):
            pass
    return None, None


class AIConversationViewSet(viewsets.ModelViewSet):
    """Manage user-owned AI assistant conversations and messages."""

    serializer_class = AIConversationSerializer
    permission_classes = [permissions.IsAuthenticated, IsOwner]
    filterset_fields = ['language', 'is_archived']
    search_fields = ['title']
    ordering_fields = ['updated_at', 'created_at']

    def get_queryset(self):
        return AIConversation.objects.filter(user=self.request.user)

    def perform_create(self, serializer):
        lang = serializer.validated_data.get(
            'language', getattr(self.request.user, 'preferred_language', 'en')
        )
        serializer.save(user=self.request.user, language=lang)

    @action(detail=True, methods=['get', 'post'], url_path='messages')
    def messages(self, request, pk=None):
        conv = self.get_object()
        if request.method == 'GET':
            qs = conv.messages.select_related('detected_category').order_by('created_at')
            page = self.paginate_queryset(qs)
            if page is not None:
                return self.get_paginated_response(AIMessageSerializer(page, many=True).data)
            return Response(AIMessageSerializer(qs, many=True).data)

        lat, lng = _parse_geo(request)
        user_msg, assistant_msg, matched = AIAssistantService.process_user_prompt(
            conversation=conv,
            prompt_text=str(request.data.get('content') or request.data.get('text') or ''),
            lat=lat,
            lng=lng,
        )
        return Response(
            {
                'conversation_id': conv.id,
                'user_message': AIMessageSerializer(user_msg).data,
                'assistant_message': AIMessageSerializer(assistant_msg).data,
                'matched_providers': ProviderPublicSerializer(
                    matched, many=True, context={'request': request}
                ).data,
            },
            status=status.HTTP_201_CREATED,
        )


class AIAssistView(APIView):
    """POST /api/ai/assist — one-shot or continuing AI prompt endpoint."""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        conv_id = request.data.get('conversation_id')
        if conv_id:
            conv = AIConversation.objects.filter(pk=conv_id, user=request.user).first()
            if conv is None:
                return Response(
                    {'error': 'AI conversation not found.'},
                    status=status.HTTP_404_NOT_FOUND,
                )
        else:
            conv = AIConversation.objects.create(
                user=request.user,
                language=request.data.get('language')
                or getattr(request.user, 'preferred_language', 'en'),
            )

        lat, lng = _parse_geo(request)
        user_msg, assistant_msg, matched = AIAssistantService.process_user_prompt(
            conversation=conv,
            prompt_text=str(request.data.get('content') or request.data.get('prompt') or ''),
            lat=lat,
            lng=lng,
        )
        return Response(
            {
                'conversation_id': conv.id,
                'user_message': AIMessageSerializer(user_msg).data,
                'assistant_message': AIMessageSerializer(assistant_msg).data,
                'matched_providers': ProviderPublicSerializer(
                    matched, many=True, context={'request': request}
                ).data,
            },
            status=status.HTTP_201_CREATED,
        )
