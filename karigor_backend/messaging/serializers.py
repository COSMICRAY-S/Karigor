"""Serializers for 1-on-1 conversations and messages."""

from rest_framework import serializers

from bookings.serializers import _get_user_avatar_url

from .models import Conversation, Message


class MessageSerializer(serializers.ModelSerializer):
    sender_name = serializers.CharField(source='sender.name', read_only=True)
    sender_avatar_url = serializers.SerializerMethodField()

    class Meta:
        model = Message
        fields = [
            'id',
            'conversation',
            'sender',
            'sender_name',
            'sender_avatar_url',
            'text',
            'client_message_id',
            'is_read',
            'read_at',
            'created_at',
        ]
        read_only_fields = ['id', 'conversation', 'sender', 'is_read', 'read_at', 'created_at']

    def get_sender_avatar_url(self, obj):
        return _get_user_avatar_url(obj.sender, self.context.get('request'))


class ConversationSerializer(serializers.ModelSerializer):
    seeker_name = serializers.CharField(source='seeker.name', read_only=True)
    seeker_avatar_url = serializers.SerializerMethodField()
    karigor_name = serializers.CharField(source='karigor.name', read_only=True)
    karigor_avatar_url = serializers.SerializerMethodField()
    service_request_title = serializers.CharField(source='service_request.title', read_only=True)
    unread_count = serializers.SerializerMethodField()

    class Meta:
        model = Conversation
        fields = [
            'id',
            'seeker',
            'seeker_name',
            'seeker_avatar_url',
            'karigor',
            'karigor_name',
            'karigor_avatar_url',
            'service_request',
            'service_request_title',
            'booking',
            'booking_request',
            'last_message_text',
            'last_message_at',
            'unread_count',
            'created_at',
            'updated_at',
        ]

    def get_seeker_avatar_url(self, obj):
        return _get_user_avatar_url(obj.seeker, self.context.get('request'))

    def get_karigor_avatar_url(self, obj):
        return _get_user_avatar_url(obj.karigor, self.context.get('request'))

    def get_unread_count(self, obj) -> int:
        request = self.context.get('request')
        if not request or not request.user.is_authenticated:
            return 0
        return obj.messages.filter(is_read=False).exclude(sender=request.user).count()
