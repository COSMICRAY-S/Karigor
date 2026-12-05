"""Serializers for 1-on-1 conversations and messages."""

from rest_framework import serializers

from .models import Conversation, Message


class MessageSerializer(serializers.ModelSerializer):
    sender_name = serializers.CharField(source='sender.name', read_only=True)

    class Meta:
        model = Message
        fields = [
            'id',
            'conversation',
            'sender',
            'sender_name',
            'text',
            'is_read',
            'read_at',
            'created_at',
        ]
        read_only_fields = ['id', 'conversation', 'sender', 'is_read', 'read_at', 'created_at']


class ConversationSerializer(serializers.ModelSerializer):
    seeker_name = serializers.CharField(source='seeker.name', read_only=True)
    karigor_name = serializers.CharField(source='karigor.name', read_only=True)
    unread_count = serializers.SerializerMethodField()

    class Meta:
        model = Conversation
        fields = [
            'id',
            'seeker',
            'seeker_name',
            'karigor',
            'karigor_name',
            'booking_request',
            'last_message_text',
            'last_message_at',
            'unread_count',
            'created_at',
            'updated_at',
        ]

    def get_unread_count(self, obj) -> int:
        request = self.context.get('request')
        if not request or not request.user.is_authenticated:
            return 0
        return obj.messages.filter(is_read=False).exclude(sender=request.user).count()
