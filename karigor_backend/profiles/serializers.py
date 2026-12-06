"""Serializers for categories, skills, profiles, locations, and images."""

from rest_framework import serializers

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


class ServiceCategorySerializer(serializers.ModelSerializer):
    class Meta:
        model = ServiceCategory
        fields = ['id', 'slug', 'name_en', 'name_bn', 'icon', 'description', 'sort_order', 'is_active']


class SkillSerializer(serializers.ModelSerializer):
    category_slug = serializers.CharField(source='category.slug', read_only=True)

    class Meta:
        model = Skill
        fields = ['id', 'category', 'category_slug', 'slug', 'name_en', 'name_bn', 'is_active']


class KarigorSkillSerializer(serializers.ModelSerializer):
    skill_name_en = serializers.CharField(source='skill.name_en', read_only=True)
    skill_name_bn = serializers.CharField(source='skill.name_bn', read_only=True)
    skill_slug = serializers.CharField(source='skill.slug', read_only=True)

    class Meta:
        model = KarigorSkill
        fields = [
            'id',
            'skill',
            'skill_slug',
            'skill_name_en',
            'skill_name_bn',
            'proficiency_level',
            'years_experience',
            'is_primary',
        ]


class ProfileImageSerializer(serializers.ModelSerializer):
    image_url = serializers.SerializerMethodField()

    class Meta:
        model = ProfileImage
        fields = ['id', 'profile_type', 'image', 'image_url', 'caption', 'is_primary', 'created_at']
        read_only_fields = ['id', 'image_url', 'created_at']

    def get_image_url(self, obj):
        if not obj.image:
            return None
        request = self.context.get('request')
        return request.build_absolute_uri(obj.image.url) if request else obj.image.url


class UserLocationSerializer(serializers.ModelSerializer):
    class Meta:
        model = UserLocation
        fields = [
            'id',
            'role_context',
            'label',
            'division',
            'district',
            'upazila',
            'address',
            'city',
            'area',
            'latitude',
            'longitude',
            'is_gps_enabled',
            'location_source',
            'is_current',
            'created_at',
            'updated_at',
        ]
        read_only_fields = ['id', 'created_at', 'updated_at']

    def validate(self, attrs):
        instance = getattr(self, 'instance', None)
        div = attrs.get('division', instance.division if instance else '')
        dist = attrs.get('district', instance.district if instance else '')
        up = attrs.get('upazila', instance.upazila if instance else '')

        norm_div, norm_dist, norm_up = normalize_admin_location(
            division=div,
            district=dist,
            upazila=up,
        )
        if 'division' in attrs or norm_div:
            attrs['division'] = norm_div
        if 'district' in attrs or norm_dist:
            attrs['district'] = norm_dist
        if 'upazila' in attrs or norm_up:
            attrs['upazila'] = norm_up

        lat = attrs.get('latitude', instance.latitude if instance else None)
        lng = attrs.get('longitude', instance.longitude if instance else None)
        if (lat is None) != (lng is None):
            raise serializers.ValidationError(
                {'location': 'Both latitude and longitude are required when saving coordinates.'}
            )

        city = attrs.get('city', instance.city if instance else '')
        area = attrs.get('area', instance.area if instance else '')
        if not city and norm_dist:
            attrs['city'] = norm_dist
            city = norm_dist

        has_admin = any([norm_div, norm_dist, norm_up, city.strip(), area.strip()])
        has_coords = lat is not None and lng is not None
        if not has_admin and not has_coords:
            raise serializers.ValidationError(
                {'location': 'Provide administrative location fields or GPS coordinates.'}
            )

        if has_coords and 'is_gps_enabled' not in attrs:
            attrs['is_gps_enabled'] = True
        if has_coords and 'location_source' not in attrs:
            attrs['location_source'] = 'gps'
        return attrs


class SeekerProfileSerializer(serializers.ModelSerializer):
    user_id = serializers.IntegerField(source='user.id', read_only=True)
    name = serializers.CharField(source='user.name', max_length=255, required=False)
    phone = serializers.CharField(
        source='user.phone', max_length=50, required=False, allow_blank=True, allow_null=True
    )
    email = serializers.EmailField(source='user.email', read_only=True)
    avatar_url = serializers.SerializerMethodField()

    class Meta:
        model = SeekerProfile
        fields = [
            'id',
            'user_id',
            'name',
            'phone',
            'email',
            'display_name',
            'bio',
            'address_line',
            'division',
            'district',
            'upazila',
            'city',
            'area',
            'preferred_payment_method',
            'emergency_contact',
            'total_requests',
            'completed_bookings',
            'is_profile_complete',
            'avatar_url',
            'created_at',
            'updated_at',
        ]
        read_only_fields = ['id', 'total_requests', 'completed_bookings', 'created_at', 'updated_at']

    def get_avatar_url(self, obj):
        request = self.context.get('request')
        images = [i for i in obj.user.profile_images.all() if i.profile_type != 'karigor_portfolio']
        chosen = (
            next((i for i in images if i.profile_type == 'seeker' and i.is_primary), None)
            or next((i for i in images if i.is_primary), None)
            or next(iter(images), None)
        )
        if not chosen or not chosen.image:
            return None
        return request.build_absolute_uri(chosen.image.url) if request else chosen.image.url

    def update(self, instance, validated_data):
        user_data = validated_data.pop('user', {})
        user = instance.user
        update_user_fields = []
        if 'name' in user_data:
            new_name = user_data['name'].strip()
            if new_name:
                user.name = new_name
                update_user_fields.append('name')
                if not validated_data.get('display_name'):
                    validated_data['display_name'] = new_name
        if 'phone' in user_data:
            raw_phone = (user_data['phone'] or '').strip()
            new_phone = raw_phone or None
            if new_phone and type(user).objects.filter(phone=new_phone).exclude(pk=user.pk).exists():
                raise serializers.ValidationError({'phone': 'এই ফোন নম্বরটি ইতিমধ্যে ব্যবহৃত হয়েছে'})
            user.phone = new_phone
            update_user_fields.append('phone')
        if update_user_fields:
            user.save(update_fields=update_user_fields + ['updated_at'])
        return super().update(instance, validated_data)

    def validate(self, attrs):
        if any(k in attrs for k in ('division', 'district', 'upazila')):
            div = attrs.get('division', self.instance.division if self.instance else '')
            dist = attrs.get('district', self.instance.district if self.instance else '')
            up = attrs.get('upazila', self.instance.upazila if self.instance else '')
            nd, ndist, nup = normalize_admin_location(division=div, district=dist, upazila=up)
            attrs['division'] = nd
            attrs['district'] = ndist
            attrs['upazila'] = nup
            if not attrs.get('city') and ndist:
                attrs['city'] = ndist
        return attrs


class KarigorProfileUpdateSerializer(serializers.ModelSerializer):
    name = serializers.CharField(max_length=255, required=False, write_only=True)
    phone = serializers.CharField(
        max_length=50, required=False, allow_blank=True, allow_null=True, write_only=True
    )
    skill_ids = serializers.ListField(
        child=serializers.IntegerField(min_value=1),
        required=False,
        write_only=True,
    )

    class Meta:
        model = KarigorProfile
        fields = [
            'name',
            'phone',
            'professional_title',
            'display_name',
            'primary_category',
            'service_category',
            'bio',
            'address_line',
            'division',
            'district',
            'upazila',
            'city',
            'area',
            'experience_years',
            'hourly_rate',
            'service_radius_km',
            'is_online',
            'is_profile_complete',
            'skill_ids',
        ]

    def validate(self, attrs):
        if any(k in attrs for k in ('division', 'district', 'upazila')):
            div = attrs.get('division', self.instance.division if self.instance else '')
            dist = attrs.get('district', self.instance.district if self.instance else '')
            up = attrs.get('upazila', self.instance.upazila if self.instance else '')
            nd, ndist, nup = normalize_admin_location(division=div, district=dist, upazila=up)
            attrs['division'] = nd
            attrs['district'] = ndist
            attrs['upazila'] = nup
            if not attrs.get('city') and ndist:
                attrs['city'] = ndist
        return attrs


class ProviderPublicSerializer(serializers.ModelSerializer):
    """Public marketplace Karigor serializer exposing only non-private professional data."""

    id = serializers.IntegerField(source='user.id', read_only=True)
    profile_id = serializers.IntegerField(source='pk', read_only=True)
    name = serializers.CharField(source='user.name', read_only=True)
    category = serializers.CharField(source='service_category', read_only=True)
    primary_category_detail = ServiceCategorySerializer(source='primary_category', read_only=True)
    skills_detail = KarigorSkillSerializer(source='karigor_skills', many=True, read_only=True)
    distance = serializers.SerializerMethodField()
    has_coordinates = serializers.SerializerMethodField()
    avatar_url = serializers.SerializerMethodField()
    portfolio_images = serializers.SerializerMethodField()

    class Meta:
        model = KarigorProfile
        fields = [
            'id',
            'profile_id',
            'name',
            'professional_title',
            'display_name',
            'category',
            'service_category',
            'primary_category',
            'primary_category_detail',
            'skills_detail',
            'is_verified',
            'verification_status',
            'is_online',
            'rating',
            'review_count',
            'bio',
            'experience_years',
            'hourly_rate',
            'service_radius_km',
            'division',
            'district',
            'upazila',
            'city',
            'area',
            'has_coordinates',
            'distance',
            'avatar_url',
            'portfolio_images',
        ]

    def get_has_coordinates(self, obj) -> bool:
        return obj.latitude is not None and obj.longitude is not None

    def get_distance(self, obj) -> float | None:
        dist = getattr(obj, '_computed_distance', None)
        if dist is None:
            return None
        return round(float(dist), 2)

    def get_avatar_url(self, obj):
        request = self.context.get('request')
        images = [i for i in obj.user.profile_images.all() if i.profile_type != 'karigor_portfolio']
        chosen = (
            next((i for i in images if i.profile_type == 'karigor' and i.is_primary), None)
            or next((i for i in images if i.is_primary), None)
            or next(iter(images), None)
        )
        if not chosen or not chosen.image:
            return None
        return request.build_absolute_uri(chosen.image.url) if request else chosen.image.url

    def get_portfolio_images(self, obj):
        request = self.context.get('request')
        portfolio = [
            i for i in obj.user.profile_images.all() if i.profile_type == 'karigor_portfolio'
        ]
        return [
            {
                'id': img.id,
                'image_url': request.build_absolute_uri(img.image.url) if request else img.image.url,
                'caption': img.caption,
            }
            for img in portfolio
            if img.image
        ]


class KarigorOwnerSerializer(ProviderPublicSerializer):
    """Owner-only Karigor serializer including private contact/address fields."""

    phone = serializers.CharField(source='user.phone', read_only=True)
    email = serializers.EmailField(source='user.email', read_only=True)

    class Meta(ProviderPublicSerializer.Meta):
        fields = ProviderPublicSerializer.Meta.fields + [
            'phone',
            'email',
            'address_line',
            'latitude',
            'longitude',
        ]
