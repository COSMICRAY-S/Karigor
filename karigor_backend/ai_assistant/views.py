"""API views for persistent Gemini AI conversations, history, and configuration status."""

from django.conf import settings
from django.utils import timezone
from rest_framework import permissions, status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from core.permissions import IsOwner
from bookings.serializers import ServiceRequestSerializer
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
    """Manage user-owned AI assistant conversations, archive state, and Gemini prompts."""

    serializer_class = AIConversationSerializer
    permission_classes = [permissions.IsAuthenticated, IsOwner]
    filterset_fields = ['language', 'is_archived']
    search_fields = ['title']
    ordering_fields = ['updated_at', 'created_at']

    def get_queryset(self):
        return AIConversation.objects.filter(user=self.request.user).prefetch_related('messages')

    def perform_create(self, serializer):
        lang = serializer.validated_data.get(
            'language', getattr(self.request.user, 'preferred_language', 'en')
        )
        serializer.save(
            user=self.request.user,
            language=lang,
            model_name=getattr(settings, 'GEMINI_MODEL', 'gemini-3.5-flash-lite'),
        )

    @action(detail=True, methods=['post'])
    def archive(self, request, pk=None):
        conv = self.get_object()
        conv.is_archived = True
        conv.archived_at = timezone.now()
        conv.save(update_fields=['is_archived', 'archived_at', 'updated_at'])
        return Response(self.get_serializer(conv).data)

    @action(detail=True, methods=['post'])
    def unarchive(self, request, pk=None):
        conv = self.get_object()
        conv.is_archived = False
        conv.archived_at = None
        conv.save(update_fields=['is_archived', 'archived_at', 'updated_at'])
        return Response(self.get_serializer(conv).data)

    @action(detail=True, methods=['get', 'post'], url_path='messages')
    def messages(self, request, pk=None):
        conv = self.get_object()
        if request.method == 'GET':
            qs = conv.messages.select_related('detected_category')
            before_id = request.query_params.get('before_id')
            if before_id:
                try:
                    qs = qs.filter(id__lt=int(before_id))
                except (TypeError, ValueError):
                    raise ValidationError({'before_id': 'before_id must be an integer.'})

            ordering = request.query_params.get('ordering', '').strip()
            if ordering in ('-created_at', 'created_at'):
                qs = qs.order_by(ordering, '-id' if ordering.startswith('-') else 'id')
            else:
                qs = qs.order_by('created_at', 'id')

            page = self.paginate_queryset(qs)
            if page is not None:
                return self.get_paginated_response(
                    AIMessageSerializer(page, many=True, context={'request': request}).data
                )
            return Response(AIMessageSerializer(qs, many=True, context={'request': request}).data)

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
                'conversation': self.get_serializer(conv).data,
                'user_message': AIMessageSerializer(user_msg, context={'request': request}).data,
                'assistant_message': AIMessageSerializer(
                    assistant_msg, context={'request': request}
                ).data,
                'matched_providers': ProviderPublicSerializer(
                    matched, many=True, context={'request': request}
                ).data,
            },
            status=status.HTTP_201_CREATED,
        )


class AIAssistView(APIView):
    """POST /api/ai/assist — one-shot or continuing Gemini AI prompt endpoint."""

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
                model_name=getattr(settings, 'GEMINI_MODEL', 'gemini-3.5-flash-lite'),
            )

        lat, lng = _parse_geo(request)
        user_msg, assistant_msg, matched = AIAssistantService.process_user_prompt(
            conversation=conv,
            prompt_text=str(
                request.data.get('content') or request.data.get('prompt') or request.data.get('text') or ''
            ),
            lat=lat,
            lng=lng,
        )
        return Response(
            {
                'conversation_id': conv.id,
                'conversation': AIConversationSerializer(conv, context={'request': request}).data,
                'user_message': AIMessageSerializer(user_msg, context={'request': request}).data,
                'assistant_message': AIMessageSerializer(
                    assistant_msg, context={'request': request}
                ).data,
                'matched_providers': ProviderPublicSerializer(
                    matched, many=True, context={'request': request}
                ).data,
            },
            status=status.HTTP_201_CREATED,
        )


class KarigorAIAssistView(APIView):
    """POST /api/ai/karigor-assist — help karigors find nearby service requests."""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        if request.user.role != 'karigor':
            raise PermissionDenied('This assistant is only available to karigors.')

        conversation_id = request.data.get('conversation_id')
        if conversation_id:
            conversation = AIConversation.objects.filter(
                pk=conversation_id,
                user=request.user,
            ).first()
            if conversation is None:
                return Response(
                    {'error': 'AI conversation not found.'},
                    status=status.HTTP_404_NOT_FOUND,
                )
        else:
            language = request.data.get('language') or getattr(
                request.user, 'preferred_language', 'en'
            )
            conversation = AIConversation.objects.create(
                user=request.user,
                language=language if language in ('en', 'bn') else 'en',
                model_name=getattr(settings, 'GEMINI_MODEL', 'gemini-3.5-flash-lite'),
            )

        user_message, assistant_message, matched_requests = (
            AIAssistantService.process_karigor_prompt(
                conversation=conversation,
                prompt_text=str(request.data.get('content') or ''),
            )
        )
        return Response(
            {
                'conversation_id': conversation.id,
                'user_message': AIMessageSerializer(
                    user_message, context={'request': request}
                ).data,
                'assistant_message': AIMessageSerializer(
                    assistant_message, context={'request': request}
                ).data,
                'matched_service_requests': ServiceRequestSerializer(
                    matched_requests, many=True, context={'request': request}
                ).data,
            },
            status=status.HTTP_201_CREATED,
        )


class AIStatusView(APIView):
    """GET /api/ai/status — reports whether Gemini AI is configured without leaking any key."""

    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        return Response(
            {
                'configured': AIAssistantService.is_configured(),
                'model': getattr(settings, 'GEMINI_MODEL', 'gemini-3.5-flash-lite'),
            }
        )
