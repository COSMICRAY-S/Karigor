"""Reusable domain services for profiles, categories, locations, and images."""

import math
from django.db import transaction
from django.db.models import Q

from core.utils import haversine_km

from .models import (
    KarigorProfile,
    KarigorSkill,
    ProfileImage,
    SeekerProfile,
    ServiceCategory,
    Skill,
    UserLocation,
)


CATEGORY_ALIASES = {
    'gas': ['গ্যাস', 'gas', 'gyas', 'gass', 'chulha', 'চুলা', 'burner'],
    'electrician': ['ইলেকট্রিক', 'ইলেকট্রিশিয়ান', 'ইলেক্ট্রিক', 'electric', 'electrician', 'wiring'],
    'plumber': ['প্লাম্ব', 'প্লাম্বার', 'প্লাম্বিং', 'plumb', 'plumber', 'plumbing', 'pipe'],
    'carpenter': ['কাঠ', 'কাঠমিস্ত্রি', 'ছুতার', 'carpenter', 'wood', 'furniture'],
    'ac-fridge': ['এসি', 'ac', 'ফ্রিজ', 'fridge', 'cooling', 'refrigerator'],
    'painter': ['রং', 'রঙ', 'paint', 'painter', 'painting'],
    'tailor': ['দর্জি', 'tailor'],
    'mechanic': ['মেকানিক', 'গাড়ি', 'mechanic', 'auto'],
    'appliances': ['যন্ত্র', 'appliance', 'appliances'],
    'mason': ['রাজমিস্ত্রি', 'mason'],
    'welder': ['ওয়েল্ড', 'weld', 'welder'],
    'cleaning': ['ক্লিনিং', 'clean', 'cleaning'],
}


class ProfileService:
    """Reusable profile, location, and media business logic."""

    @staticmethod
    def resolve_category(raw_category: str | None) -> ServiceCategory | None:
        if not raw_category or not raw_category.strip():
            return None
        needle = raw_category.strip()
        needle_lower = needle.lower()

        exact = ServiceCategory.objects.filter(
            Q(slug__iexact=needle_lower)
            | Q(name_en__iexact=needle)
            | Q(name_bn__iexact=needle)
        ).first()
        if exact:
            return exact

        for slug, keywords in CATEGORY_ALIASES.items():
            if any(k in needle_lower for k in keywords):
                cat = ServiceCategory.objects.filter(slug=slug).first()
                if cat:
                    return cat

        return ServiceCategory.objects.filter(
            Q(name_en__icontains=needle) | Q(name_bn__icontains=needle)
        ).first()

    @classmethod
    @transaction.atomic
    def ensure_profile_for_role(cls, user, role: str):
        if role == 'seeker':
            profile, _ = SeekerProfile.objects.get_or_create(
                user=user,
                defaults={'display_name': user.name},
            )
            return profile

        default_cat = cls.resolve_category('প্লাম্বার')
        profile, _ = KarigorProfile.objects.get_or_create(
            user=user,
            defaults={
                'display_name': user.name,
                'primary_category': default_cat,
                'service_category': default_cat.name_bn if default_cat else 'প্লাম্বার',
                'is_verified': False,
                'is_online': True,
                'bio': 'নতুন নিবন্ধিত কারিগর। আমার সেবা পেতে যোগাযোগ করুন।',
            },
        )
        return profile

    @classmethod
    @transaction.atomic
    def update_user_location(
        cls,
        user,
        *,
        latitude: float,
        longitude: float,
        role_context: str = 'shared',
        address: str = '',
        city: str = '',
        area: str = '',
        label: str = 'Current',
    ) -> UserLocation:
        UserLocation.objects.filter(user=user, is_current=True).update(is_current=False)
        loc = UserLocation.objects.create(
            user=user,
            role_context=role_context,
            latitude=latitude,
            longitude=longitude,
            address=address.strip(),
            city=city.strip(),
            area=area.strip(),
            label=label.strip() or 'Current',
            is_current=True,
        )

        if hasattr(user, 'karigor_profile'):
            kp = user.karigor_profile
            kp.latitude = latitude
            kp.longitude = longitude
            if address and not kp.address_line:
                kp.address_line = address.strip()
            if city and not kp.city:
                kp.city = city.strip()
            if area and not kp.area:
                kp.area = area.strip()
            kp.save(update_fields=['latitude', 'longitude', 'address_line', 'city', 'area', 'updated_at'])

        return loc

    @staticmethod
    @transaction.atomic
    def set_primary_image(profile_image: ProfileImage) -> ProfileImage:
        ProfileImage.objects.filter(
            user=profile_image.user,
            profile_type=profile_image.profile_type,
            is_primary=True,
        ).exclude(pk=profile_image.pk).update(is_primary=False)
        profile_image.is_primary = True
        profile_image.save(update_fields=['is_primary', 'updated_at'])
        return profile_image

    @classmethod
    @transaction.atomic
    def update_karigor_profile(cls, kp: KarigorProfile, *, validated_data: dict) -> KarigorProfile:
        from rest_framework.exceptions import ValidationError as DRFValidationError

        new_name = validated_data.pop('name', None)
        has_phone = 'phone' in validated_data
        raw_phone = validated_data.pop('phone', None)

        user = kp.user
        user_fields = []
        if new_name is not None and new_name.strip():
            user.name = new_name.strip()
            user_fields.append('name')
            if not validated_data.get('display_name'):
                validated_data['display_name'] = user.name
        if has_phone:
            clean_phone = (raw_phone or '').strip() or None
            if clean_phone and type(user).objects.filter(phone=clean_phone).exclude(pk=user.pk).exists():
                raise DRFValidationError({'phone': 'এই ফোন নম্বরটি ইতিমধ্যে ব্যবহৃত হয়েছে'})
            user.phone = clean_phone
            user_fields.append('phone')
        if user_fields:
            user.save(update_fields=user_fields + ['updated_at'])

        category_input = validated_data.pop('service_category', None)
        primary_cat = validated_data.pop('primary_category', None)
        skill_ids = validated_data.pop('skill_ids', None)

        if primary_cat is not None:
            kp.primary_category = primary_cat
            kp.service_category = primary_cat.name_bn
        elif category_input is not None:
            cleaned = category_input.strip()
            resolved = cls.resolve_category(cleaned)
            if resolved:
                kp.primary_category = resolved
                kp.service_category = resolved.name_bn
            elif cleaned:
                kp.service_category = cleaned

        for attr, value in validated_data.items():
            setattr(kp, attr, value)
        kp.save()

        if skill_ids is not None:
            skills = list(Skill.objects.filter(id__in=skill_ids, is_active=True))
            KarigorSkill.objects.filter(karigor=kp).exclude(skill_id__in=[s.id for s in skills]).delete()
            for idx, skill in enumerate(skills):
                KarigorSkill.objects.get_or_create(
                    karigor=kp,
                    skill=skill,
                    defaults={'is_primary': idx == 0},
                )

        return kp

    @classmethod
    def filter_and_sort_providers(
        cls,
        queryset,
        *,
        category: str | None = None,
        search: str | None = None,
        skill: str | None = None,
        location: str | None = None,
        is_online: str | None = None,
        is_verified: str | None = None,
        min_rating: str | None = None,
        max_rate: str | None = None,
        min_experience: str | None = None,
        lat: float | None = None,
        lng: float | None = None,
        radius_km: float | None = None,
        sort: str | None = None,
    ):
        if category and category.strip() not in ('', 'সব', 'সব ধরন', 'all', 'All'):
            cat_str = category.strip()
            resolved = cls.resolve_category(cat_str)
            if resolved:
                queryset = queryset.filter(
                    Q(primary_category=resolved)
                    | Q(service_category__icontains=resolved.name_bn)
                    | Q(service_category__icontains=resolved.name_en)
                    | Q(service_category__icontains=cat_str)
                )
            else:
                queryset = queryset.filter(service_category__icontains=cat_str)

        if search and search.strip():
            q = search.strip()
            queryset = queryset.filter(
                Q(user__name__icontains=q)
                | Q(display_name__icontains=q)
                | Q(professional_title__icontains=q)
                | Q(bio__icontains=q)
                | Q(service_category__icontains=q)
                | Q(primary_category__name_en__icontains=q)
                | Q(primary_category__name_bn__icontains=q)
                | Q(skills__name_en__icontains=q)
                | Q(skills__name_bn__icontains=q)
                | Q(city__icontains=q)
                | Q(area__icontains=q)
            ).distinct()

        if skill and skill.strip():
            s = skill.strip()
            queryset = queryset.filter(
                Q(skills__slug__iexact=s)
                | Q(skills__name_en__icontains=s)
                | Q(skills__name_bn__icontains=s)
                | Q(professional_title__icontains=s)
            ).distinct()

        if location and location.strip():
            loc_str = location.strip()
            queryset = queryset.filter(
                Q(city__icontains=loc_str)
                | Q(area__icontains=loc_str)
                | Q(address_line__icontains=loc_str)
            )

        if is_online is not None and is_online.lower() in ('true', '1', 'false', '0'):
            queryset = queryset.filter(is_online=is_online.lower() in ('true', '1'))

        if is_verified is not None and is_verified.lower() in ('true', '1', 'false', '0'):
            queryset = queryset.filter(is_verified=is_verified.lower() in ('true', '1'))

        if min_rating is not None:
            try:
                queryset = queryset.filter(rating__gte=float(min_rating))
            except (TypeError, ValueError):
                pass

        if max_rate is not None and str(max_rate).strip():
            try:
                queryset = queryset.filter(hourly_rate__lte=float(max_rate))
            except (TypeError, ValueError):
                pass

        if min_experience is not None and str(min_experience).strip():
            try:
                queryset = queryset.filter(experience_years__gte=int(min_experience))
            except (TypeError, ValueError):
                pass

        has_location = lat is not None and lng is not None
        if has_location and radius_km is not None:
            # Bounding-box pre-filter before exact Haversine distance filtering
            lat_delta = radius_km / 111.0
            cos_lat = max(0.01, abs(math.cos(math.radians(lat))))
            lng_delta = radius_km / (111.0 * cos_lat)
            queryset = queryset.filter(
                latitude__isnull=False,
                longitude__isnull=False,
                latitude__range=(lat - lat_delta, lat + lat_delta),
                longitude__range=(lng - lng_delta, lng + lng_delta),
            )

        providers = list(queryset)
        for kp in providers:
            if has_location and kp.latitude is not None and kp.longitude is not None:
                kp._computed_distance = haversine_km(lat, lng, kp.latitude, kp.longitude)
            else:
                kp._computed_distance = 0.0

        if has_location and radius_km is not None:
            providers = [kp for kp in providers if kp._computed_distance <= radius_km]

        sort_key = (sort or 'status').lower()
        if sort_key == 'distance':
            providers.sort(key=lambda kp: (kp._computed_distance, -float(kp.rating)))
        elif sort_key == 'rating':
            providers.sort(key=lambda kp: (-float(kp.rating), -int(kp.review_count), kp._computed_distance))
        elif sort_key == 'hourly_rate':
            providers.sort(key=lambda kp: (float(kp.hourly_rate), kp._computed_distance))
        elif sort_key == 'hourly_rate_desc':
            providers.sort(key=lambda kp: (-float(kp.hourly_rate), -float(kp.rating)))
        elif sort_key == 'experience':
            providers.sort(key=lambda kp: (-int(kp.experience_years), -float(kp.rating)))
        else:
            providers.sort(key=lambda kp: (-int(kp.is_online), kp._computed_distance, -float(kp.rating)))

        return providers
