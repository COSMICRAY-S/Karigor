"""Google Gemini AI service using official google-genai SDK with persistent history & reliability."""

from datetime import timedelta
from decimal import Decimal
import logging
import math
import re
import time

import httpx2
from django.conf import settings
from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from google import genai
from google.genai import errors as genai_errors
from google.genai import types
from rest_framework import status as http_status
from rest_framework.exceptions import APIException, Throttled, ValidationError

from bookings.models import ServiceRequest
from core.utils import haversine_km
from profiles.models import KarigorProfile, ServiceCategory
from profiles.services import CATEGORY_ALIASES, ProfileService

from .models import AIConversation, AIMessage

logger = logging.getLogger(__name__)
BN_DIGITS = str.maketrans('০১২৩৪৫৬৭৮৯', '0123456789')

SAFETY_TIPS = {
    'gas': {
        'bn': 'গ্যাসের গন্ধ পেলে প্রথমেই চুলা ও মেইন ভালভ বন্ধ করে দিন এবং জানালা খুলে দিন। ম্যাচ বা সুইচ জ্বালাবেন না।',
        'en': 'If you smell gas, turn off the stove and main valve immediately, open windows, and avoid sparks or switches.',
    },
    'plumber': {
        'bn': 'পাইপ বা কল লিক করলে মেইন পানির ভালভ বন্ধ রাখুন, এতে পানির অপচয় ও ঘরের ক্ষতি কমবে।',
        'en': 'Shut off the main water valve to prevent water damage until the plumber arrives.',
    },
    'electrician': {
        'bn': 'শর্ট সার্কিট বা স্পার্কের সন্দেহ হলে মেইন ব্রেকার বন্ধ করুন এবং ভেজা হাতে সুইচ স্পর্শ করবেন না।',
        'en': 'Turn off the main circuit breaker if you notice sparks or a burning smell, and never touch switches with wet hands.',
    },
    'carpenter': {
        'bn': 'দরজা বা ফার্নিচার ভাঙা থাকলে স্ক্রু ও অংশগুলো আলাদা করে রাখুন এবং জোর করে টানাটানি করবেন না।',
        'en': 'Keep loose screws or hinges aside and avoid forcing jammed doors or drawers.',
    },
    'ac-fridge': {
        'bn': 'এসি থেকে পানি পড়লে বা ফ্রিজ ঠান্ডা না হলে টেকনিশিয়ান আসা পর্যন্ত ইউনিট বন্ধ রাখুন।',
        'en': 'Switch off the AC or fridge unit until a technician inspects the drain or compressor.',
    },
    'painter': {
        'bn': 'রং করার আগে দেয়ালের ড্যাম্প বা ফাটল থাকলে কারিগরকে আগে জানিয়ে রাখুন।',
        'en': 'Let the painter know about any wall dampness or cracks beforehand for proper surface prep.',
    },
}


class GeminiServiceUnavailable(APIException):
    status_code = http_status.HTTP_503_SERVICE_UNAVAILABLE
    default_detail = 'Gemini AI service is currently unavailable.'
    default_code = 'gemini_unavailable'


class GeminiQuotaExceeded(APIException):
    status_code = http_status.HTTP_429_TOO_MANY_REQUESTS
    default_detail = 'AI quota limit exceeded. Please try again later.'
    default_code = 'gemini_quota_exceeded'


class GeminiGatewayTimeout(APIException):
    status_code = http_status.HTTP_504_GATEWAY_TIMEOUT
    default_detail = {
        'error_code': 'gemini_timeout',
        'error': (
            'Gemini took too long to respond. Please retry shortly; '
            'this message was not saved to chat history.'
        ),
    }
    default_code = 'gemini_timeout'


class AIAssistantService:
    """Server-side Gemini AI integration backed by live KarigorProfile queries and persistent history."""

    @staticmethod
    def is_configured() -> bool:
        return bool(getattr(settings, 'GEMINI_API_KEY', '').strip())

    @staticmethod
    def extract_budget(text: str) -> Decimal | None:
        normalized = text.translate(BN_DIGITS)
        match = re.search(r'(\d{2,6})\s*(?:টাকা|taka|tk|bdt|৳)?', normalized, re.IGNORECASE)
        if match:
            try:
                return Decimal(match.group(1))
            except Exception:
                return None
        return None

    @staticmethod
    def detect_category(text: str) -> ServiceCategory | None:
        lower = text.lower()
        for slug, keys in CATEGORY_ALIASES.items():
            if any(k.lower() in lower for k in keys):
                cat = ServiceCategory.objects.filter(slug=slug, is_active=True).first()
                if cat:
                    return cat
        return ProfileService.resolve_category(text)

    @staticmethod
    def _build_system_instruction(
        *,
        lang: str,
        category: ServiceCategory | None,
        matched: list[KarigorProfile],
    ) -> str:
        categories = list(
            ServiceCategory.objects.filter(is_active=True).values_list('name_en', 'name_bn')
        )
        cat_text = ', '.join(f'{en} ({bn})' for en, bn in categories) or 'Plumber, Electrician, Gas Line'

        matched_summary = 'No matched providers passed.'
        if category and matched:
            provider_lines = [
                f'- {kp.user.name} ({kp.service_category}, rating {kp.rating}, area: {kp.area or kp.city or "Local"})'
                for kp in matched
            ]
            matched_summary = (
                f'Detected category: {category.name_en} ({category.name_bn}). '
                f'Online Karigors found in marketplace ({len(matched)}):\n' + '\n'.join(provider_lines)
            )
        elif category:
            matched_summary = (
                f'Detected category: {category.name_en} ({category.name_bn}), '
                'but no matching Karigors are currently online.'
            )

        return (
            'You are Karigor Khoj AI, the helpful assistant for a local home-service marketplace in Bangladesh.\n'
            'Your role:\n'
            '1. Help users diagnose household/repair problems safely and give immediate safety precautions.\n'
            '2. Recommend the right Karigor trade/category from: ' + cat_text + '.\n'
            '3. Help users draft or improve a clear Service Request title and description when asked.\n'
            '4. Reply in the same language as the user (Bangla if the user writes in Bangla or Banglish, English if English; '
            f'default user UI preference is "{lang}").\n'
            'Strict rules:\n'
            '- NEVER claim that a booking has been made or that a Karigor has been hired or dispatched.\n'
            '- NEVER reveal private user data (phone numbers, emails, passwords, API keys, or other users\' chats).\n'
            '- Give a direct, useful recommendation first, then at most one brief next step or question.\n'
            '- Keep the reply to 2 short sentences and under 45 words unless the user asks for detail.\n'
            '- Use plain text only: no Markdown, headings, lists, or repeated draft templates.\n'
            '- Do not repeat provider availability or safety tips already shown separately in the app.\n'
            f'Live Marketplace Context:\n{matched_summary}'
        )

    @staticmethod
    def _enforce_rate_limit(user) -> None:
        max_per_min = max(1, int(getattr(settings, 'AI_RATE_LIMIT_PER_MINUTE', 20)))
        cutoff = timezone.now() - timedelta(minutes=1)
        recent_count = AIMessage.objects.filter(
            conversation__user=user,
            sender_type='user',
            created_at__gte=cutoff,
        ).count()
        if recent_count >= max_per_min:
            raise Throttled(
                detail='Too many AI requests. Please wait a minute before sending another message.'
            )

    @classmethod
    def _call_gemini(
        cls,
        *,
        model_name: str,
        system_instruction: str,
        contents: list[types.Content],
    ) -> str:
        api_key = getattr(settings, 'GEMINI_API_KEY', '').strip()
        if not api_key:
            raise GeminiServiceUnavailable(
                detail={
                    'error_code': 'gemini_not_configured',
                    'error': 'Google Gemini API is not configured on the server. Set GEMINI_API_KEY in karigor_backend/.env.',
                }
            )

        timeout_ms = int(getattr(settings, 'GEMINI_TIMEOUT_MS', 15000))
        client = genai.Client(
            api_key=api_key,
            http_options=types.HttpOptions(
                timeout=timeout_ms,
                retry_options=types.HttpRetryOptions(attempts=1),
            ),
        )
        config = types.GenerateContentConfig(
            system_instruction=system_instruction,
            max_output_tokens=180,
        )

        last_exc: Exception | None = None
        for attempt in range(2):
            try:
                response = client.models.generate_content(
                    model=model_name,
                    contents=contents,
                    config=config,
                )
                text = (getattr(response, 'text', None) or '').strip()
                if not text:
                    raise GeminiServiceUnavailable(
                        detail={
                            'error_code': 'gemini_empty_response',
                            'error': 'Gemini returned an empty response. Please rephrase and try again.',
                        }
                    )
                return text
            except genai_errors.ClientError as exc:
                code = getattr(exc, 'code', None)
                logger.warning('Gemini ClientError (status=%s)', code)
                if code == 429:
                    raise GeminiQuotaExceeded(
                        detail={
                            'error_code': 'gemini_quota_exceeded',
                            'error': 'Gemini API quota limit reached. Please try again later.',
                        }
                    ) from exc
                if code == 408:
                    last_exc = exc
                    logger.warning('Gemini request timed out (status=%s)', code)
                    if attempt == 0:
                        time.sleep(0.5 * (2 ** attempt))
                        continue
                    raise GeminiGatewayTimeout() from exc
                raise GeminiServiceUnavailable(
                    detail={
                        'error_code': 'gemini_client_error',
                        'error': (
                            'Gemini rejected the request. Check the API key, model access, '
                            'and request configuration.'
                        ),
                    }
                ) from exc
            except (
                genai_errors.ServerError,
                httpx2.TimeoutException,
                httpx2.NetworkError,
                TimeoutError,
                ConnectionError,
            ) as exc:
                last_exc = exc
                code = getattr(exc, 'code', None)
                logger.warning(
                    'Transient Gemini error on attempt %d (type=%s, status=%s)',
                    attempt + 1,
                    type(exc).__name__,
                    code,
                )
                if attempt == 0:
                    time.sleep(0.5 * (2 ** attempt))
                    continue
            except GeminiServiceUnavailable:
                raise
            except Exception as exc:
                last_exc = exc
                logger.warning('Unexpected Gemini SDK error: %s', type(exc).__name__)
                break

        if isinstance(last_exc, (httpx2.TimeoutException, TimeoutError)) or getattr(
            last_exc, 'code', None
        ) in (408, 504):
            raise GeminiGatewayTimeout() from last_exc

        raise GeminiServiceUnavailable(
            detail={
                'error_code': 'gemini_request_failed',
                'error': (
                    'Gemini is temporarily unavailable after a network or server error. '
                    'Please retry shortly; this message was not saved to chat history.'
                ),
            }
        ) from last_exc

    @classmethod
    def process_user_prompt(
        cls,
        *,
        conversation: AIConversation,
        prompt_text: str,
        lat: float | None = None,
        lng: float | None = None,
        radius_km: float = 20.0,
    ) -> tuple[AIMessage, AIMessage, list[KarigorProfile]]:
        cleaned = prompt_text.strip()
        max_chars = int(getattr(settings, 'AI_MAX_PROMPT_CHARS', 2000))
        if not cleaned:
            raise ValidationError({'content': 'Message content cannot be empty.'})
        if len(cleaned) > max_chars:
            raise ValidationError({'content': f'Message exceeds {max_chars} character limit.'})

        cls._enforce_rate_limit(conversation.user)

        category = cls.detect_category(cleaned)
        budget = cls.extract_budget(cleaned)
        lang = conversation.language or getattr(conversation.user, 'preferred_language', 'en')

        matched: list[KarigorProfile] = []
        safety_tip = ''
        if category is not None:
            qs = (
                KarigorProfile.objects.select_related('user', 'primary_category')
                .prefetch_related('karigor_skills__skill', 'user__profile_images')
                .filter(user__is_active=True)
            )
            matched = ProfileService.filter_and_sort_providers(
                qs,
                category=category.slug,
                is_online='true',
                lat=lat,
                lng=lng,
                radius_km=radius_km if (lat is not None and lng is not None) else None,
                sort='distance' if (lat is not None and lng is not None) else 'rating',
            )[:5]
            tip_entry = SAFETY_TIPS.get(category.slug)
            if tip_entry:
                safety_tip = tip_entry.get(lang, tip_entry['en'])

        # Build multi-turn context from existing stored history before appending current prompt
        history_msgs = list(conversation.messages.order_by('-created_at')[:12])
        history_msgs.reverse()

        contents: list[types.Content] = []
        for msg in history_msgs:
            role = 'user' if msg.sender_type == 'user' else 'model'
            contents.append(types.Content(role=role, parts=[types.Part.from_text(text=msg.content)]))
        contents.append(types.Content(role='user', parts=[types.Part.from_text(text=cleaned)]))

        model_name = (
            getattr(settings, 'GEMINI_MODEL', 'gemini-3.5-flash-lite')
            or 'gemini-3.5-flash-lite'
        )
        system_instruction = cls._build_system_instruction(
            lang=lang, category=category, matched=matched
        )

        reply_text = cls._call_gemini(
            model_name=model_name,
            system_instruction=system_instruction,
            contents=contents,
        )

        suggested_title = ''
        suggested_desc = ''
        if category is not None:
            suggested_title = (
                f'{category.name_bn} সেবা প্রয়োজন' if lang == 'bn' else f'{category.name_en} Service Needed'
            )
            suggested_desc = cleaned[:500]

        with transaction.atomic():
            user_msg = AIMessage.objects.create(
                conversation=conversation,
                sender_type='user',
                content=cleaned,
                detected_category=category,
                extracted_budget=budget,
            )
            assistant_msg = AIMessage.objects.create(
                conversation=conversation,
                sender_type='assistant',
                content=reply_text,
                detected_category=category,
                extracted_budget=budget,
                safety_tip=safety_tip,
                model_used=model_name,
                suggested_request_title=suggested_title,
                suggested_request_description=suggested_desc,
                recommended_provider_ids=[kp.user_id for kp in matched],
            )

            update_fields = ['model_name', 'updated_at']
            conversation.model_name = model_name
            if conversation.title in ('', 'Karigor AI Chat', 'New AI Chat'):
                conversation.title = cleaned[:80]
                update_fields.append('title')
            conversation.save(update_fields=update_fields)

        return user_msg, assistant_msg, matched

    @classmethod
    def process_karigor_prompt(
        cls,
        *,
        conversation: AIConversation,
        prompt_text: str,
    ) -> tuple[AIMessage, AIMessage, list[ServiceRequest]]:
        cleaned = prompt_text.strip()
        max_chars = int(getattr(settings, 'AI_MAX_PROMPT_CHARS', 2000))
        if not cleaned:
            raise ValidationError({'content': 'Message content cannot be empty.'})
        if len(cleaned) > max_chars:
            raise ValidationError({'content': f'Message exceeds {max_chars} character limit.'})

        cls._enforce_rate_limit(conversation.user)
        category = cls.detect_category(cleaned)
        lang = conversation.language or getattr(conversation.user, 'preferred_language', 'en')
        profile = KarigorProfile.objects.filter(user=conversation.user).first()

        queryset = (
            ServiceRequest.objects.select_related(
                'seeker', 'seeker__seeker_profile', 'category', 'required_skill',
                'target_karigor', 'selected_karigor',
            )
            .prefetch_related(
                'images', 'applications', 'bookings', 'seeker__profile_images',
                'selected_karigor__profile_images',
            )
            .filter(status__in=('open', 'pending'), is_archived=False)
            .exclude(seeker=conversation.user)
        )
        if category is not None:
            queryset = queryset.filter(category=category)

        profile_location = ''
        if profile and profile.latitude is not None and profile.longitude is not None:
            radius = float(profile.service_radius_km or 10)
            latitude_delta = radius / 111.0
            longitude_delta = radius / (
                111.0 * max(0.01, abs(math.cos(math.radians(profile.latitude))))
            )
            queryset = queryset.filter(
                latitude__isnull=False,
                longitude__isnull=False,
                latitude__range=(profile.latitude - latitude_delta, profile.latitude + latitude_delta),
                longitude__range=(profile.longitude - longitude_delta, profile.longitude + longitude_delta),
            )
            requests = []
            for service_request in queryset.order_by('-created_at')[:100]:
                distance = haversine_km(
                    profile.latitude,
                    profile.longitude,
                    service_request.latitude,
                    service_request.longitude,
                )
                if distance <= radius:
                    service_request._computed_distance = distance
                    requests.append(service_request)
            requests.sort(key=lambda service_request: service_request._computed_distance)
            profile_location = profile.area or profile.upazila or profile.district or profile.division
        elif profile and profile.upazila:
            profile_location = profile.upazila
            queryset = queryset.filter(
                Q(upazila__iexact=profile.upazila) | Q(area__icontains=profile.upazila)
            )
            requests = list(queryset.order_by('-created_at')[:20])
        elif profile and (profile.area or profile.city):
            profile_location = profile.area or profile.city
            queryset = queryset.filter(
                Q(area__icontains=profile_location)
                | Q(address__icontains=profile_location)
                | Q(city__iexact=profile_location)
            )
            requests = list(queryset.order_by('-created_at')[:20])
        elif profile and profile.district:
            profile_location = profile.district
            queryset = queryset.filter(
                Q(district__iexact=profile.district) | Q(city__iexact=profile.district)
            )
            requests = list(queryset.order_by('-created_at')[:20])
        elif profile and profile.division:
            profile_location = profile.division
            queryset = queryset.filter(division__iexact=profile.division)
            requests = list(queryset.order_by('-created_at')[:20])
        else:
            requests = []

        requests = requests[:10]
        request_lines = []
        for service_request in requests:
            request_location = ', '.join(
                part
                for part in (
                    service_request.area,
                    service_request.upazila,
                    service_request.district or service_request.city,
                )
                if part
            ) or 'Location not provided'
            request_lines.append(
                f'- #{service_request.id}: '
                f'{service_request.title or service_request.description[:80]} | '
                f'{service_request.category.name_en if service_request.category else "Service"} | '
                f'{request_location} | Budget: {service_request.budget_amount} BDT | '
                f'{service_request.description[:180]}'
            )
        location_summary = profile_location or 'not set in the karigor profile'
        system_instruction = (
            'You are Karigor Khoj AI, an assistant for service providers in Bangladesh. '
            'Help the karigor find relevant, open service requests posted by seekers near their service area. '
            'Use only the supplied live requests; do not invent jobs, contact details, or availability. '
            'Reply in the same language as the user (Bangla for Bangla/Banglish; otherwise English). '
            'Be brief and mention that matching request cards are shown below. '
            f'The karigor service area is {location_summary}. '
            f'Live matching open requests ({len(requests)}):\n'
            + ('\n'.join(request_lines) if request_lines else 'No matching open requests were found.')
        )

        history = list(conversation.messages.order_by('-created_at')[:12])
        history.reverse()
        contents = [
            types.Content(
                role='user' if message.sender_type == 'user' else 'model',
                parts=[types.Part.from_text(text=message.content)],
            )
            for message in history
        ]
        contents.append(types.Content(role='user', parts=[types.Part.from_text(text=cleaned)]))
        model_name = (
            getattr(settings, 'GEMINI_MODEL', 'gemini-3.5-flash-lite')
            or 'gemini-3.5-flash-lite'
        )
        reply_text = cls._call_gemini(
            model_name=model_name,
            system_instruction=system_instruction,
            contents=contents,
        )

        with transaction.atomic():
            user_msg = AIMessage.objects.create(
                conversation=conversation,
                sender_type='user',
                content=cleaned,
                detected_category=category,
            )
            assistant_msg = AIMessage.objects.create(
                conversation=conversation,
                sender_type='assistant',
                content=reply_text,
                detected_category=category,
                model_used=model_name,
                matched_service_request_ids=[
                    service_request.id for service_request in requests
                ],
            )
            conversation.model_name = model_name
            if conversation.title in ('', 'Karigor AI Chat', 'New AI Chat'):
                conversation.title = cleaned[:80]
            conversation.save(update_fields=['model_name', 'title', 'updated_at'])

        return user_msg, assistant_msg, requests
