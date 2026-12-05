"""Admin registration for AI assistant models."""

from django.contrib import admin

from .models import AIConversation, AIMessage


@admin.register(AIConversation)
class AIConversationAdmin(admin.ModelAdmin):
    list_display = ('id', 'user', 'title', 'language', 'is_archived', 'updated_at')
    list_filter = ('language', 'is_archived')


@admin.register(AIMessage)
class AIMessageAdmin(admin.ModelAdmin):
    list_display = ('id', 'conversation', 'sender_type', 'detected_category', 'extracted_budget', 'created_at')
    list_filter = ('sender_type', 'detected_category')
