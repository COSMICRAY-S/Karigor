"""API views for 1-on-1 conversations and messages."""

from django.db.models import Q
from django.shortcuts import get_object_or_404
from rest_framework import permissions, status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response

from accounts.models import User
from bookings.models import BookingRequest

from .models import Conversation
from .serializers import ConversationSerializer, MessageSerializer
from .services import MessagingService


class ConversationViewSet(viewsets.ReadOnlyModelViewSet):
    """List, start, read, and post messages inside 1-on-1 conversations."""

    serializer_class = ConversationSerializer
    permission_classes = [permissions.IsAuthenticated]
    search_fields = ['seeker__name', 'karigor__name', 'last_message_text']
    ordering_fields = ['last_message_at', 'created_at']

    def get_queryset(self):
        user = self.request.user
        qs = Conversation.objects.select_related('seeker', 'karigor', 'booking_request')
        if user.is_staff:
            return qs
        return qs.filter(Q(seeker=user) | Q(karigor=user))

    @action(detail=False, methods=['post'])
    def start(self, request):
        karigor_id = request.data.get('karigor_id')
        seeker_id = request.data.get('seeker_id')
        participant_id = request.data.get('participant_id')

        if karigor_id:
            seeker = request.user
            karigor = get_object_or_404(User, pk=karigor_id)
        elif seeker_id:
            seeker = get_object_or_404(User, pk=seeker_id)
            karigor = request.user
        elif participant_id:
            other = get_object_or_404(User, pk=participant_id)
            if request.user.role == 'karigor':
                seeker, karigor = other, request.user
            else:
                seeker, karigor = request.user, other
        else:
            raise ValidationError({'karigor_id': 'karigor_id, seeker_id, or participant_id is required.'})

        br = None
        if request.data.get('booking_request'):
            br = get_object_or_404(BookingRequest, pk=request.data['booking_request'])

        conv = MessagingService.get_or_create_conversation(
            seeker=seeker, karigor=karigor, booking_request=br
        )
        return Response(
            self.get_serializer(conv).data,
            status=status.HTTP_201_CREATED,
        )

    @action(detail=True, methods=['get', 'post'], url_path='messages')
    def messages(self, request, pk=None):
        conv = self.get_object()
        MessagingService.assert_participant(conv, request.user)

        if request.method == 'GET':
            qs = conv.messages.select_related('sender').order_by('created_at')
            page = self.paginate_queryset(qs)
            if page is not None:
                return self.get_paginated_response(MessageSerializer(page, many=True).data)
            return Response(MessageSerializer(qs, many=True).data)

        msg = MessagingService.send_message(
            conversation=conv,
            sender=request.user,
            text=str(request.data.get('text', '')),
        )
        return Response(MessageSerializer(msg).data, status=status.HTTP_201_CREATED)

    @action(detail=True, methods=['post'], url_path='mark-read')
    def mark_read(self, request, pk=None):
        conv = self.get_object()
        updated = MessagingService.mark_read(conversation=conv, reader=request.user)
        return Response({'marked_read': updated})
