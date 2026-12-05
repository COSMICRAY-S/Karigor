"""AI intent detection, budget extraction, safety tips, and live DB provider matching."""

import re
from decimal import Decimal

from django.db import transaction
from rest_framework.exceptions import ValidationError

from profiles.models import KarigorProfile, ServiceCategory
from profiles.services import CATEGORY_ALIASES, ProfileService

from .models import AIConversation, AIMessage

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


class AIAssistantService:
    """Server-side multilingual intent analysis backed by live KarigorProfile queries."""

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

    @classmethod
    @transaction.atomic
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
        if not cleaned:
            raise ValidationError({'content': 'বার্তা খালি হতে পারবে না'})

        category = cls.detect_category(cleaned)
        budget = cls.extract_budget(cleaned)

        user_msg = AIMessage.objects.create(
            conversation=conversation,
            sender_type='user',
            content=cleaned,
            detected_category=category,
            extracted_budget=budget,
        )

        lang = conversation.language or getattr(conversation.user, 'preferred_language', 'en')
        matched: list[KarigorProfile] = []
        safety_tip = ''

        if category is None:
            reply_text = (
                'দুঃখিত, ঠিক কোন ধরনের কারিগর দরকার বুঝতে পারিনি। যেমন: "প্লাম্বার লাগবে" বা "electrician needed" লিখে জানান।'
                if lang == 'bn'
                else 'Sorry, I could not identify the trade needed. Try e.g. "I need a plumber" or "gas line leak".'
            )
        else:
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

            if matched:
                if lang == 'bn':
                    budget_str = f' (বাজেট ৳{int(budget)})' if budget is not None else ''
                    reply_text = f'আপনার জন্য {len(matched)} জন অনলাইন {category.name_bn} কারিগর পাওয়া গেছে{budget_str}:'
                else:
                    budget_str = f' within budget ৳{int(budget)}' if budget is not None else ''
                    reply_text = f'Found {len(matched)} online {category.name_en} provider(s){budget_str}:'
            else:
                reply_text = (
                    f'এই মুহূর্তে কোনো {category.name_bn} কারিগর অনলাইনে নেই, তবে একটি সার্ভিস রিকোয়েস্ট পোস্ট করতে পারেন।'
                    if lang == 'bn'
                    else f'No {category.name_en} providers are online right now, but you can post a service request.'
                )

        assistant_msg = AIMessage.objects.create(
            conversation=conversation,
            sender_type='assistant',
            content=reply_text,
            detected_category=category,
            extracted_budget=budget,
            safety_tip=safety_tip,
            recommended_provider_ids=[kp.user_id for kp in matched],
        )

        # Update conversation title on first prompt if generic
        if conversation.title == 'Karigor AI Chat':
            conversation.title = cleaned[:80]
            conversation.save(update_fields=['title', 'updated_at'])
        else:
            conversation.save(update_fields=['updated_at'])

        return user_msg, assistant_msg, matched
