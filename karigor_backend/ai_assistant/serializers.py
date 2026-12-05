"""Serializers for AI conversations and messages."""

from rest_framework import serializers

from .models import AIConversation, AIMessage


class AIMessageSerializer(serializers.ModelSerializer):
    detected_category_slug = serializers.CharField(
        source='detected_category.slug', read_only=True
    )
    detected_category_name_en = serializers.CharField(
        source='detected_category.name_en', read_only=True
    )
    detected_category_name_bn = serializers.CharField(
        source='detected_category.name_bn', read_only=True
    )

    class Meta:
        model = AIMessage
        fields = [
            'id',
            'conversation',
            'sender_type',
            'content',
            'detected_category',
            'detected_category_slug',
            'detected_category_name_en',
            'detected_category_name_bn',
            'extracted_budget',
            'safety_tip',
            'recommended_provider_ids',
            'created_at',
        ]
        read_only_fields = fields


class AIConversationSerializer(serializers.ModelSerializer):
    class Meta:
        model = AIConversation
        fields = ['id', 'title', 'language', 'is_archived', 'created_at', 'updated_at']
        read_only_fields = ['id', 'created_at', 'updated_at']
