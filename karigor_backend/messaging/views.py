"""API views for 1-on-1 conversations, messages, pagination, and read receipts."""

from django.db.models import Q
from django.shortcuts import get_object_or_404
from rest_framework import permissions, status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response

from accounts.models import User
from bookings.models import Booking, BookingRequest, ServiceRequest

from .models import Conversation
from .serializers import ConversationSerializer, MessageSerializer
from .services import MessagingService


class ConversationViewSet(viewsets.ReadOnlyModelViewSet):
    """List, start, read, paginate, and post messages inside 1-on-1 conversations."""

    serializer_class = ConversationSerializer
    permission_classes = [permissions.IsAuthenticated]
    search_fields = ['seeker__name', 'karigor__name', 'last_message_text', 'service_request__title']
    ordering_fields = ['last_message_at', 'created_at']

    def get_queryset(self):
        user = self.request.user
        qs = (
            Conversation.objects.select_related(
                'seeker', 'karigor', 'service_request', 'booking', 'booking_request'
            )
            .prefetch_related('seeker__profile_images', 'karigor__profile_images')
        )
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
            raise ValidationError(
                {'karigor_id': 'karigor_id, seeker_id, or participant_id is required.'}
            )

        br = None
        if request.data.get('booking_request'):
            br = get_object_or_404(BookingRequest, pk=request.data['booking_request'])
        sr = None
        if request.data.get('service_request'):
            sr = get_object_or_404(ServiceRequest, pk=request.data['service_request'])
        bk = None
        if request.data.get('booking'):
            bk = get_object_or_404(Booking, pk=request.data['booking'])

        conv = MessagingService.get_or_create_conversation(
            seeker=seeker,
            karigor=karigor,
            booking_request=br,
            service_request=sr,
            booking=bk,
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
            qs = conv.messages.select_related('sender').prefetch_related('sender__profile_images')

            # Incremental sync for real-time polling fallback
            after_id = request.query_params.get('after_id')
            if after_id:
                try:
                    qs = qs.filter(id__gt=int(after_id)).order_by('created_at', 'id')
                    return Response(
                        MessageSerializer(qs, many=True, context={'request': request}).data
                    )
                except (TypeError, ValueError):
                    raise ValidationError({'after_id': 'after_id must be an integer.'})

            # Older message cursor support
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
                    MessageSerializer(page, many=True, context={'request': request}).data
                )
            return Response(MessageSerializer(qs, many=True, context={'request': request}).data)

        msg = MessagingService.send_message(
            conversation=conv,
            sender=request.user,
            text=str(request.data.get('text', '')),
            client_message_id=str(request.data.get('client_message_id', '')),
        )
        return Response(
            MessageSerializer(msg, context={'request': request}).data,
            status=status.HTTP_201_CREATED,
        )

    @action(detail=True, methods=['post'], url_path='mark-read')
    def mark_read(self, request, pk=None):
        conv = self.get_object()
        updated = MessagingService.mark_read(conversation=conv, reader=request.user)
        return Response({'marked_read': updated})

    @action(detail=False, methods=['get'], url_path='unread-count')
    def unread_count(self, request):
        return Response({'unread_count': MessagingService.total_unread_count(user=request.user)})
