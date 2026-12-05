"""Admin registration for messaging models."""

from django.contrib import admin

from .models import Conversation, Message


@admin.register(Conversation)
class ConversationAdmin(admin.ModelAdmin):
    list_display = ('id', 'seeker', 'karigor', 'last_message_at', 'created_at')
    search_fields = ('seeker__name', 'karigor__name', 'last_message_text')


@admin.register(Message)
class MessageAdmin(admin.ModelAdmin):
    list_display = ('id', 'conversation', 'sender', 'is_read', 'created_at')
    list_filter = ('is_read',)
