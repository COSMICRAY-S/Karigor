"""Serializers for persistent AI conversations and messages."""

from rest_framework import serializers

from profiles.models import KarigorProfile
from profiles.serializers import ProviderPublicSerializer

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
    recommended_providers = serializers.SerializerMethodField()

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
            'model_used',
            'suggested_request_title',
            'suggested_request_description',
            'recommended_provider_ids',
            'recommended_providers',
            'created_at',
        ]
        read_only_fields = fields

    def get_recommended_providers(self, obj):
        ids = obj.recommended_provider_ids or []
        if not ids:
            return []
        profiles = list(
            KarigorProfile.objects.select_related('user', 'primary_category')
            .prefetch_related('karigor_skills__skill', 'user__profile_images')
            .filter(user_id__in=ids, user__is_active=True)
        )
        by_id = {kp.user_id: kp for kp in profiles}
        ordered = [by_id[i] for i in ids if i in by_id]
        return ProviderPublicSerializer(ordered, many=True, context=self.context).data


class AIConversationSerializer(serializers.ModelSerializer):
    last_message_preview = serializers.SerializerMethodField()
    message_count = serializers.SerializerMethodField()

    class Meta:
        model = AIConversation
        fields = [
            'id',
            'title',
            'language',
            'model_name',
            'is_archived',
            'archived_at',
            'last_message_preview',
            'message_count',
            'created_at',
            'updated_at',
        ]
        read_only_fields = ['id', 'model_name', 'archived_at', 'created_at', 'updated_at']

    def get_last_message_preview(self, obj) -> str:
        last_msg = obj.messages.order_by('-created_at').first()
        return last_msg.content[:140] if last_msg else ''

    def get_message_count(self, obj) -> int:
        return obj.messages.count()
