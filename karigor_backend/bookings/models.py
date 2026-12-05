"""Models for ServiceRequest, BookingRequest, Booking, and Review."""

from django.conf import settings
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models

from core.models import TimeStampedModel


class ServiceRequest(TimeStampedModel):
    """Open or category-targeted service need posted by a Seeker."""

    STATUS_CHOICES = (
        ('open', 'Open'),
        ('matched', 'Matched'),
        ('in_progress', 'In Progress'),
        ('completed', 'Completed'),
        ('cancelled', 'Cancelled'),
    )

    seeker = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='service_requests',
    )
    category = models.ForeignKey(
        'profiles.ServiceCategory',
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='service_requests',
    )
    target_karigor = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='targeted_service_requests',
    )
    title = models.CharField(max_length=200, blank=True, default='')
    description = models.TextField()
    address = models.CharField(max_length=255, blank=True, default='')
    latitude = models.FloatField(null=True, blank=True)
    longitude = models.FloatField(null=True, blank=True)
    budget_amount = models.DecimalField(
        max_digits=10,
        decimal_places=2,
        default=0.00,
        validators=[MinValueValidator(0)],
    )
    preferred_time = models.DateTimeField(null=True, blank=True)
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default='open', db_index=True)

    class Meta:
        db_table = 'service_requests'
        ordering = ['-created_at']
        indexes = [
            models.Index(fields=['seeker', 'status'], name='idx_sr_seeker_status'),
            models.Index(fields=['category', 'status'], name='idx_sr_cat_status'),
        ]
        constraints = [
            models.CheckConstraint(
                condition=models.Q(budget_amount__gte=0),
                name='chk_sr_budget_nonneg',
            ),
        ]

    def __str__(self) -> str:
        return f'ServiceRequest<{self.id}:{self.status}>'


class BookingRequest(TimeStampedModel):
    """Direct hire request sent to a specific Karigor (also backs legacy /api/jobs)."""

    STATUS_CHOICES = (
        ('pending', 'Pending'),
        ('accepted', 'Accepted'),
        ('rejected', 'Rejected'),
        ('cancelled', 'Cancelled'),
        ('completed', 'Completed'),
    )

    service_request = models.ForeignKey(
        ServiceRequest,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='booking_requests',
    )
    seeker = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='sent_booking_requests',
    )
    karigor = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='received_booking_requests',
    )
    description = models.TextField()
    location = models.CharField(max_length=255, blank=True, default='')
    latitude = models.FloatField(null=True, blank=True)
    longitude = models.FloatField(null=True, blank=True)
    proposed_amount = models.DecimalField(
        max_digits=10,
        decimal_places=2,
        default=0.00,
        validators=[MinValueValidator(0)],
    )
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default='pending', db_index=True)
    responded_at = models.DateTimeField(null=True, blank=True)
    completed_at = models.DateTimeField(null=True, blank=True)
    cancellation_reason = models.CharField(max_length=255, blank=True, default='')

    class Meta:
        db_table = 'job_requests'
        ordering = ['-created_at']
        indexes = [
            models.Index(fields=['seeker', 'status'], name='idx_br_seeker_status'),
            models.Index(fields=['karigor', 'status'], name='idx_br_karigor_status'),
        ]
        constraints = [
            models.CheckConstraint(
                condition=~models.Q(seeker=models.F('karigor')),
                name='chk_br_distinct_users',
            ),
            models.CheckConstraint(
                condition=models.Q(proposed_amount__gte=0),
                name='chk_br_amount_nonneg',
            ),
        ]

    def __str__(self) -> str:
        return f'BookingRequest<{self.id}:{self.seeker_id}->{self.karigor_id}:{self.status}>'


class Booking(TimeStampedModel):
    """Confirmed booking created atomically when a BookingRequest is accepted."""

    STATUS_CHOICES = (
        ('confirmed', 'Confirmed'),
        ('in_progress', 'In Progress'),
        ('completed', 'Completed'),
        ('cancelled', 'Cancelled'),
    )

    booking_request = models.OneToOneField(
        BookingRequest,
        on_delete=models.CASCADE,
        related_name='booking',
    )
    service_request = models.ForeignKey(
        ServiceRequest,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='bookings',
    )
    seeker = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='seeker_bookings',
    )
    karigor = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='karigor_bookings',
    )
    agreed_amount = models.DecimalField(
        max_digits=10,
        decimal_places=2,
        default=0.00,
        validators=[MinValueValidator(0)],
    )
    scheduled_at = models.DateTimeField(null=True, blank=True)
    location = models.CharField(max_length=255, blank=True, default='')
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default='confirmed', db_index=True)
    started_at = models.DateTimeField(null=True, blank=True)
    completed_at = models.DateTimeField(null=True, blank=True)
    cancelled_at = models.DateTimeField(null=True, blank=True)
    notes = models.TextField(blank=True, default='')

    class Meta:
        db_table = 'bookings'
        ordering = ['-created_at']
        indexes = [
            models.Index(fields=['seeker', 'status'], name='idx_bk_seeker_status'),
            models.Index(fields=['karigor', 'status'], name='idx_bk_karigor_status'),
        ]
        constraints = [
            models.CheckConstraint(
                condition=~models.Q(seeker=models.F('karigor')),
                name='chk_bk_distinct_users',
            ),
            models.CheckConstraint(
                condition=models.Q(agreed_amount__gte=0),
                name='chk_bk_amount_nonneg',
            ),
        ]

    def __str__(self) -> str:
        return f'Booking<{self.id}:{self.status}>'


class Review(TimeStampedModel):
    """Verified review submitted by a Seeker after a completed Booking."""

    booking = models.OneToOneField(
        Booking,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='review',
    )
    booking_request = models.OneToOneField(
        BookingRequest,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='review',
    )
    seeker = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='given_reviews',
    )
    karigor = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='received_reviews',
    )
    rating = models.PositiveSmallIntegerField(
        validators=[MinValueValidator(1), MaxValueValidator(5)]
    )
    comment = models.TextField()

    class Meta:
        db_table = 'reviews'
        ordering = ['-created_at']
        indexes = [
            models.Index(fields=['karigor', '-created_at'], name='idx_rev_karigor'),
            models.Index(fields=['seeker', '-created_at'], name='idx_rev_seeker'),
        ]
        constraints = [
            models.CheckConstraint(
                condition=models.Q(rating__gte=1) & models.Q(rating__lte=5),
                name='chk_rev_rating_range',
            ),
            models.CheckConstraint(
                condition=~models.Q(seeker=models.F('karigor')),
                name='chk_rev_distinct_users',
            ),
        ]

    def __str__(self) -> str:
        return f'Review<{self.id}:karigor={self.karigor_id}:rating={self.rating}>'
