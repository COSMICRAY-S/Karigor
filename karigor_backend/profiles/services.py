"""Reusable domain services for profiles, categories, locations, and images."""

import math
from django.db import transaction
from django.db.models import Q

from core.utils import haversine_km

from .bangladesh_locations import normalize_admin_location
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
        latitude: float | None = None,
        longitude: float | None = None,
        role_context: str = 'shared',
        division: str = '',
        district: str = '',
        upazila: str = '',
        address: str = '',
        city: str = '',
        area: str = '',
        label: str = 'Current',
        is_gps_enabled: bool | None = None,
        location_source: str | None = None,
    ) -> UserLocation:
        norm_div, norm_dist, norm_up = normalize_admin_location(
            division=division,
            district=district,
            upazila=upazila,
        )
        clean_city = city.strip() or norm_dist
        clean_area = area.strip()
        clean_addr = address.strip()
        has_coords = latitude is not None and longitude is not None
        gps_flag = is_gps_enabled if is_gps_enabled is not None else has_coords
        source_val = location_source or ('gps' if has_coords else 'manual')

        UserLocation.objects.filter(user=user, is_current=True).update(is_current=False)
        loc = UserLocation.objects.create(
            user=user,
            role_context=role_context,
            division=norm_div,
            district=norm_dist,
            upazila=norm_up,
            latitude=latitude,
            longitude=longitude,
            address=clean_addr,
            city=clean_city,
            area=clean_area,
            label=label.strip() or 'Current',
            is_gps_enabled=gps_flag,
            location_source=source_val,
            is_current=True,
        )

        # Sync non-empty administrative fields back to active user profile(s)
        for attr in ('karigor_profile', 'seeker_profile'):
            if hasattr(user, attr):
                prof = getattr(user, attr)
                changed = []
                if norm_div:
                    prof.division = norm_div
                    changed.append('division')
                if norm_dist:
                    prof.district = norm_dist
                    changed.append('district')
                if norm_up or (norm_dist and 'upazila' not in changed):
                    prof.upazila = norm_up
                    changed.append('upazila')
                if clean_city:
                    prof.city = clean_city
                    changed.append('city')
                if clean_area:
                    prof.area = clean_area
                    changed.append('area')
                if clean_addr:
                    prof.address_line = clean_addr
                    changed.append('address_line')
                if attr == 'karigor_profile' and has_coords:
                    prof.latitude = latitude
                    prof.longitude = longitude
                    changed.extend(['latitude', 'longitude'])
                if changed:
                    prof.save(update_fields=list(dict.fromkeys(changed + ['updated_at'])))

        return loc

    @staticmethod
    @transaction.atomic
    def clear_user_gps_coordinates(user) -> UserLocation | None:
        loc = UserLocation.objects.filter(user=user, is_current=True).order_by('-created_at').first()
        if loc:
            loc.latitude = None
            loc.longitude = None
            loc.is_gps_enabled = False
            loc.location_source = 'manual'
            loc.save(update_fields=['latitude', 'longitude', 'is_gps_enabled', 'location_source', 'updated_at'])
        if hasattr(user, 'karigor_profile'):
            kp = user.karigor_profile
            kp.latitude = None
            kp.longitude = None
            kp.save(update_fields=['latitude', 'longitude', 'updated_at'])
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
        division: str | None = None,
        district: str | None = None,
        upazila: str | None = None,
        area: str | None = None,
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
                Q(division__icontains=loc_str)
                | Q(district__icontains=loc_str)
                | Q(upazila__icontains=loc_str)
                | Q(city__icontains=loc_str)
                | Q(area__icontains=loc_str)
                | Q(address_line__icontains=loc_str)
            )

        if division and division.strip():
            queryset = queryset.filter(division__iexact=division.strip())

        if district and district.strip():
            dist_str = district.strip()
            queryset = queryset.filter(Q(district__iexact=dist_str) | Q(city__iexact=dist_str))

        if upazila and upazila.strip():
            up_str = upazila.strip()
            queryset = queryset.filter(Q(upazila__iexact=up_str) | Q(area__icontains=up_str))

        if area and area.strip():
            queryset = queryset.filter(area__icontains=area.strip())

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
                kp._computed_distance = None

        if has_location and radius_km is not None:
            providers = [
                kp
                for kp in providers
                if kp._computed_distance is not None and kp._computed_distance <= radius_km
            ]

        def _dist_key(kp):
            return (kp._computed_distance is None, kp._computed_distance if kp._computed_distance is not None else 0.0)

        sort_key = (sort or 'status').lower()
        if sort_key == 'distance':
            providers.sort(key=lambda kp: (*_dist_key(kp), -float(kp.rating)))
        elif sort_key == 'rating':
            providers.sort(key=lambda kp: (-float(kp.rating), -int(kp.review_count), *_dist_key(kp)))
        elif sort_key == 'hourly_rate':
            providers.sort(key=lambda kp: (float(kp.hourly_rate), *_dist_key(kp)))
        elif sort_key == 'hourly_rate_desc':
            providers.sort(key=lambda kp: (-float(kp.hourly_rate), -float(kp.rating)))
        elif sort_key == 'experience':
            providers.sort(key=lambda kp: (-int(kp.experience_years), -float(kp.rating)))
        else:
            providers.sort(key=lambda kp: (-int(kp.is_online), *_dist_key(kp), -float(kp.rating)))

        return providers
