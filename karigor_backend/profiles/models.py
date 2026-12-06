"""Models for ServiceCategory, Skill, SeekerProfile, KarigorProfile, UserLocation, ProfileImage."""

from django.conf import settings
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models

from core.models import TimeStampedModel
from core.utils import validate_image_file


class ServiceCategory(TimeStampedModel):
    """Canonical bilingual service categories."""

    slug = models.SlugField(max_length=80, unique=True)
    name_en = models.CharField(max_length=120)
    name_bn = models.CharField(max_length=120)
    icon = models.CharField(max_length=20, blank=True, default='')
    description = models.TextField(blank=True, default='')
    sort_order = models.PositiveIntegerField(default=0)
    is_active = models.BooleanField(default=True, db_index=True)

    class Meta:
        db_table = 'service_categories'
        ordering = ['sort_order', 'name_en']
        indexes = [
            models.Index(fields=['is_active', 'sort_order'], name='idx_cat_active_sort'),
        ]

    def __str__(self) -> str:
        return f'{self.name_en} ({self.name_bn})'


class Skill(TimeStampedModel):
    """Granular trade skills belonging to a ServiceCategory."""

    category = models.ForeignKey(ServiceCategory, on_delete=models.CASCADE, related_name='skills')
    slug = models.SlugField(max_length=100, unique=True)
    name_en = models.CharField(max_length=120)
    name_bn = models.CharField(max_length=120)
    is_active = models.BooleanField(default=True, db_index=True)

    class Meta:
        db_table = 'skills'
        ordering = ['name_en']
        indexes = [
            models.Index(fields=['category', 'is_active'], name='idx_skill_cat_active'),
        ]

    def __str__(self) -> str:
        return self.name_en


class BaseProfile(TimeStampedModel):
    """Reusable abstract profile fields shared between SeekerProfile and KarigorProfile."""

    display_name = models.CharField(max_length=255, blank=True, default='')
    bio = models.TextField(blank=True, default='')
    address_line = models.CharField(max_length=255, blank=True, default='')
    division = models.CharField(max_length=80, blank=True, default='', db_index=True)
    district = models.CharField(max_length=80, blank=True, default='', db_index=True)
    upazila = models.CharField(max_length=100, blank=True, default='', db_index=True)
    city = models.CharField(max_length=100, blank=True, default='')
    area = models.CharField(max_length=100, blank=True, default='')
    is_profile_complete = models.BooleanField(default=False)

    class Meta:
        abstract = True


class SeekerProfile(BaseProfile):
    """Profile data specific to the service-seeker side of a User account."""

    user = models.OneToOneField(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='seeker_profile',
    )
    preferred_payment_method = models.CharField(max_length=40, blank=True, default='cash')
    emergency_contact = models.CharField(max_length=50, blank=True, default='')
    total_requests = models.PositiveIntegerField(default=0)
    completed_bookings = models.PositiveIntegerField(default=0)

    class Meta:
        db_table = 'seeker_profiles'

    def __str__(self) -> str:
        return f'SeekerProfile<{self.user_id}>'


class KarigorProfile(BaseProfile):
    """Profile data specific to the service-provider (Karigor) side of a User account."""

    VERIFICATION_CHOICES = (
        ('unverified', 'Unverified'),
        ('pending', 'Pending'),
        ('verified', 'Verified'),
        ('rejected', 'Rejected'),
    )

    user = models.OneToOneField(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='karigor_profile',
    )
    professional_title = models.CharField(max_length=150, blank=True, default='')
    primary_category = models.ForeignKey(
        ServiceCategory,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='karigors',
    )
    service_category = models.CharField(max_length=100, default='প্লাম্বার', db_index=True)
    skills = models.ManyToManyField(
        Skill,
        through='KarigorSkill',
        related_name='karigors',
        blank=True,
    )
    is_verified = models.BooleanField(default=False, db_index=True)
    verification_status = models.CharField(
        max_length=20,
        choices=VERIFICATION_CHOICES,
        default='unverified',
    )
    is_online = models.BooleanField(default=False, db_index=True)
    rating = models.DecimalField(
        max_digits=3,
        decimal_places=2,
        default=0.00,
        validators=[MinValueValidator(0), MaxValueValidator(5)],
    )
    review_count = models.PositiveIntegerField(default=0)
    experience_years = models.PositiveSmallIntegerField(default=0)
    hourly_rate = models.DecimalField(
        max_digits=10,
        decimal_places=2,
        default=0.00,
        validators=[MinValueValidator(0)],
    )
    service_radius_km = models.DecimalField(
        max_digits=5,
        decimal_places=2,
        default=10.00,
        validators=[MinValueValidator(1), MaxValueValidator(100)],
    )
    latitude = models.FloatField(null=True, blank=True, db_index=True)
    longitude = models.FloatField(null=True, blank=True, db_index=True)

    class Meta:
        db_table = 'karigor_profiles'
        indexes = [
            models.Index(fields=['is_online', 'service_category'], name='idx_kp_online_cat'),
            models.Index(fields=['latitude', 'longitude'], name='idx_kp_coords'),
            models.Index(fields=['district', 'upazila'], name='idx_kp_dist_upazila'),
            models.Index(fields=['-rating', '-is_online'], name='idx_kp_rating_online'),
        ]
        constraints = [
            models.CheckConstraint(
                condition=models.Q(rating__gte=0) & models.Q(rating__lte=5),
                name='chk_kp_rating_range',
            ),
            models.CheckConstraint(
                condition=models.Q(hourly_rate__gte=0),
                name='chk_kp_hourly_rate_nonneg',
            ),
        ]

    def __str__(self) -> str:
        return f'KarigorProfile<{self.user_id}:{self.service_category}>'


class KarigorSkill(TimeStampedModel):
    """Through-model linking KarigorProfile and Skill with expertise metadata."""

    PROFICIENCY_CHOICES = (
        ('beginner', 'Beginner'),
        ('intermediate', 'Intermediate'),
        ('expert', 'Expert'),
    )

    karigor = models.ForeignKey(
        KarigorProfile,
        on_delete=models.CASCADE,
        related_name='karigor_skills',
    )
    skill = models.ForeignKey(
        Skill,
        on_delete=models.CASCADE,
        related_name='karigor_skills',
    )
    proficiency_level = models.CharField(
        max_length=20,
        choices=PROFICIENCY_CHOICES,
        default='intermediate',
    )
    years_experience = models.PositiveSmallIntegerField(default=1)
    is_primary = models.BooleanField(default=False)

    class Meta:
        db_table = 'karigor_skills'
        constraints = [
            models.UniqueConstraint(fields=['karigor', 'skill'], name='uniq_karigor_skill'),
        ]

    def __str__(self) -> str:
        return f'{self.karigor_id}:{self.skill_id}'


class UserLocation(TimeStampedModel):
    """Saved or current GPS location entries for a User."""

    ROLE_CONTEXT_CHOICES = (
        ('shared', 'Shared'),
        ('seeker', 'Seeker'),
        ('karigor', 'Karigor'),
    )
    SOURCE_CHOICES = (
        ('manual', 'Manual'),
        ('gps', 'GPS Auto-Detect'),
    )

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='locations',
    )
    role_context = models.CharField(max_length=20, choices=ROLE_CONTEXT_CHOICES, default='shared')
    label = models.CharField(max_length=80, blank=True, default='Current')
    division = models.CharField(max_length=80, blank=True, default='', db_index=True)
    district = models.CharField(max_length=80, blank=True, default='', db_index=True)
    upazila = models.CharField(max_length=100, blank=True, default='', db_index=True)
    address = models.CharField(max_length=255, blank=True, default='')
    city = models.CharField(max_length=100, blank=True, default='')
    area = models.CharField(max_length=100, blank=True, default='')
    latitude = models.FloatField(
        null=True, blank=True, validators=[MinValueValidator(-90), MaxValueValidator(90)]
    )
    longitude = models.FloatField(
        null=True, blank=True, validators=[MinValueValidator(-180), MaxValueValidator(180)]
    )
    is_gps_enabled = models.BooleanField(default=False)
    location_source = models.CharField(max_length=20, choices=SOURCE_CHOICES, default='manual')
    is_current = models.BooleanField(default=True, db_index=True)

    class Meta:
        db_table = 'user_locations'
        indexes = [
            models.Index(fields=['user', 'is_current'], name='idx_uloc_user_current'),
        ]

    def __str__(self) -> str:
        return f'UserLocation<{self.user_id}:{self.latitude},{self.longitude}>'


class ProfileImage(TimeStampedModel):
    """Uploaded profile images supporting shared, seeker, or karigor profile contexts."""

    PROFILE_TYPE_CHOICES = (
        ('shared', 'Shared'),
        ('seeker', 'Seeker'),
        ('karigor', 'Karigor'),
        ('karigor_portfolio', 'Karigor Portfolio'),
    )

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='profile_images',
    )
    profile_type = models.CharField(max_length=20, choices=PROFILE_TYPE_CHOICES, default='shared')
    image = models.ImageField(
        upload_to='profile_images/%Y/%m/',
        validators=[validate_image_file],
    )
    caption = models.CharField(max_length=200, blank=True, default='')
    is_primary = models.BooleanField(default=False, db_index=True)

    class Meta:
        db_table = 'profile_images'
        indexes = [
            models.Index(fields=['user', 'profile_type', 'is_primary'], name='idx_pimg_user_type'),
        ]

    def __str__(self) -> str:
        return f'ProfileImage<{self.user_id}:{self.profile_type}>'
