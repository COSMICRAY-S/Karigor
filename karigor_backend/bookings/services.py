"""Transactional domain services for service requests, bookings, and reviews."""

from decimal import Decimal

from django.db import transaction
from django.db.models import Avg, Count, F
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User
from notifications.services import NotificationService
from profiles.models import KarigorProfile, SeekerProfile
from profiles.services import ProfileService

from .models import Booking, BookingRequest, Review, ServiceRequest


class BookingService:
    """Atomic workflows for booking lifecycle and verified review aggregation."""

    @staticmethod
    @transaction.atomic
    def create_service_request(
        *,
        seeker: User,
        description: str,
        title: str = '',
        category=None,
        target_karigor: User | None = None,
        address: str = '',
        latitude: float | None = None,
        longitude: float | None = None,
        budget_amount: Decimal = Decimal('0.00'),
        preferred_time=None,
    ) -> ServiceRequest:
        if target_karigor and target_karigor.id == seeker.id:
            raise ValidationError({'target_karigor': 'আপনি নিজেকে অনুরোধ পাঠাতে পারবেন না'})

        ProfileService.ensure_profile_for_role(seeker, 'seeker')
        sr = ServiceRequest.objects.create(
            seeker=seeker,
            category=category,
            target_karigor=target_karigor,
            title=title.strip() or description.strip()[:80],
            description=description.strip(),
            address=address.strip(),
            latitude=latitude,
            longitude=longitude,
            budget_amount=budget_amount,
            preferred_time=preferred_time,
        )
        SeekerProfile.objects.filter(user=seeker).update(total_requests=F('total_requests') + 1)
        return sr

    @staticmethod
    @transaction.atomic
    def create_booking_request(
        *,
        seeker: User,
        karigor: User,
        description: str,
        location: str = '',
        proposed_amount: Decimal = Decimal('0.00'),
        latitude: float | None = None,
        longitude: float | None = None,
        service_request: ServiceRequest | None = None,
    ) -> BookingRequest:
        if seeker.id == karigor.id:
            raise ValidationError({'karigor_id': 'নিজেকে কাজের অনুরোধ পাঠানো যাবে না'})
        if not hasattr(karigor, 'karigor_profile') and karigor.role != 'karigor':
            raise ValidationError({'karigor_id': 'নির্বাচিত ব্যবহারকারী একজন কারিগর নন'})

        ProfileService.ensure_profile_for_role(seeker, 'seeker')
        ProfileService.ensure_profile_for_role(karigor, 'karigor')

        if service_request is not None and service_request.seeker_id != seeker.id:
            raise PermissionDenied('You do not own this service request.')

        br = BookingRequest.objects.create(
            service_request=service_request,
            seeker=seeker,
            karigor=karigor,
            description=description.strip(),
            location=location.strip(),
            latitude=latitude,
            longitude=longitude,
            proposed_amount=proposed_amount,
            status='pending',
        )

        SeekerProfile.objects.filter(user=seeker).update(total_requests=F('total_requests') + 1)

        NotificationService.create_notification(
            user=karigor,
            title='নতুন কাজের অনুরোধ',
            body=f'{seeker.name} আপনার জন্য একটি নতুন কাজের অনুরোধ পাঠিয়েছেন।',
            notification_type='booking_request',
            reference_type='booking_request',
            reference_id=br.id,
        )
        return br

    @staticmethod
    @transaction.atomic
    def transition_booking_request(
        *,
        booking_request: BookingRequest,
        actor: User,
        target_status: str,
        reason: str = '',
        scheduled_at=None,
    ) -> BookingRequest:
        br = BookingRequest.objects.select_for_update().get(pk=booking_request.pk)

        if actor.id not in (br.seeker_id, br.karigor_id) and not actor.is_staff:
            raise PermissionDenied('এই কাজের অনুরোধ পরিবর্তন করার অনুমতি আপনার নেই')

        current = br.status
        now = timezone.now()

        if target_status == current:
            return br

        if target_status == 'accepted':
            if actor.id != br.karigor_id and not actor.is_staff:
                raise PermissionDenied('শুধুমাত্র নির্ধারিত কারিগর অনুরোধ গ্রহণ করতে পারবেন')
            if current != 'pending':
                raise ValidationError({'status': f'Cannot accept request in "{current}" state.'})

            br.status = 'accepted'
            br.responded_at = now
            br.save(update_fields=['status', 'responded_at', 'updated_at'])

            Booking.objects.get_or_create(
                booking_request=br,
                defaults={
                    'service_request': br.service_request,
                    'seeker': br.seeker,
                    'karigor': br.karigor,
                    'agreed_amount': br.proposed_amount,
                    'scheduled_at': scheduled_at,
                    'location': br.location,
                    'status': 'confirmed',
                },
            )
            if br.service_request_id:
                ServiceRequest.objects.filter(pk=br.service_request_id).update(status='matched')

            NotificationService.create_notification(
                user=br.seeker,
                title='অনুরোধ গৃহীত হয়েছে',
                body=f'{br.karigor.name} আপনার কাজের অনুরোধ গ্রহণ করেছেন।',
                notification_type='booking_request',
                reference_type='booking_request',
                reference_id=br.id,
            )

        elif target_status == 'rejected':
            if actor.id != br.karigor_id and not actor.is_staff:
                raise PermissionDenied('শুধুমাত্র নির্ধারিত কারিগর অনুরোধ প্রত্যাখ্যান করতে পারবেন')
            if current != 'pending':
                raise ValidationError({'status': f'Cannot reject request in "{current}" state.'})

            br.status = 'rejected'
            br.responded_at = now
            br.cancellation_reason = reason.strip()
            br.save(update_fields=['status', 'responded_at', 'cancellation_reason', 'updated_at'])

            NotificationService.create_notification(
                user=br.seeker,
                title='অনুরোধ প্রত্যাখ্যাত হয়েছে',
                body=f'{br.karigor.name} এই মুহূর্তে অনুরোধটি গ্রহণ করতে পারেননি।',
                notification_type='booking_request',
                reference_type='booking_request',
                reference_id=br.id,
            )

        elif target_status == 'cancelled':
            if actor.id != br.seeker_id and not actor.is_staff:
                raise PermissionDenied('শুধুমাত্র সেবাপ্রার্থী অনুরোধ বাতিল করতে পারবেন')
            if current not in ('pending', 'accepted'):
                raise ValidationError({'status': f'Cannot cancel request in "{current}" state.'})

            br.status = 'cancelled'
            br.cancellation_reason = reason.strip()
            br.save(update_fields=['status', 'cancellation_reason', 'updated_at'])

            Booking.objects.filter(booking_request=br).exclude(status='completed').update(
                status='cancelled', cancelled_at=now
            )
            NotificationService.create_notification(
                user=br.karigor,
                title='অনুরোধ বাতিল হয়েছে',
                body=f'{br.seeker.name} কাজের অনুরোধটি বাতিল করেছেন।',
                notification_type='booking_request',
                reference_type='booking_request',
                reference_id=br.id,
            )

        elif target_status == 'completed':
            if current != 'accepted':
                raise ValidationError({'status': 'কেবল গৃহীত কাজ সম্পন্ন হিসেবে চিহ্নিত করা যাবে'})

            br.status = 'completed'
            br.completed_at = now
            br.save(update_fields=['status', 'completed_at', 'updated_at'])

            booking, _ = Booking.objects.get_or_create(
                booking_request=br,
                defaults={
                    'service_request': br.service_request,
                    'seeker': br.seeker,
                    'karigor': br.karigor,
                    'agreed_amount': br.proposed_amount,
                    'location': br.location,
                    'status': 'completed',
                    'completed_at': now,
                },
            )
            if booking.status != 'completed':
                booking.status = 'completed'
                booking.completed_at = now
                booking.save(update_fields=['status', 'completed_at', 'updated_at'])

            if br.service_request_id:
                ServiceRequest.objects.filter(pk=br.service_request_id).update(status='completed')

            SeekerProfile.objects.filter(user=br.seeker).update(
                completed_bookings=F('completed_bookings') + 1
            )

            NotificationService.create_notification(
                user=br.seeker,
                title='কাজ সম্পন্ন হয়েছে',
                body=f'{br.karigor.name} কাজটি সম্পন্ন করেছেন। অনুগ্রহ করে রিভিউ দিন।',
                notification_type='booking',
                reference_type='booking',
                reference_id=booking.id,
            )

        else:
            raise ValidationError({'status': f'Unsupported status transition: {target_status}'})

        return br

    @classmethod
    @transaction.atomic
    def transition_booking(cls, *, booking: Booking, actor: User, target_status: str) -> Booking:
        bk = Booking.objects.select_for_update().get(pk=booking.pk)
        if actor.id not in (bk.seeker_id, bk.karigor_id) and not actor.is_staff:
            raise PermissionDenied('You do not have permission to update this booking.')

        now = timezone.now()
        if target_status == 'in_progress':
            if actor.id != bk.karigor_id and not actor.is_staff:
                raise PermissionDenied('Only the assigned karigor can start this booking.')
            if bk.status != 'confirmed':
                raise ValidationError({'status': f'Cannot start booking in "{bk.status}" state.'})
            bk.status = 'in_progress'
            bk.started_at = now
            bk.save(update_fields=['status', 'started_at', 'updated_at'])
            if bk.service_request_id:
                ServiceRequest.objects.filter(pk=bk.service_request_id).update(status='in_progress')
            return bk

        if target_status == 'completed':
            if bk.status not in ('confirmed', 'in_progress'):
                raise ValidationError({'status': f'Cannot complete booking in "{bk.status}" state.'})
            bk.status = 'completed'
            bk.completed_at = now
            bk.save(update_fields=['status', 'completed_at', 'updated_at'])
            BookingRequest.objects.filter(pk=bk.booking_request_id).update(
                status='completed', completed_at=now
            )
            if bk.service_request_id:
                ServiceRequest.objects.filter(pk=bk.service_request_id).update(status='completed')
            SeekerProfile.objects.filter(user=bk.seeker).update(
                completed_bookings=F('completed_bookings') + 1
            )
            return bk

        if target_status == 'cancelled':
            if bk.status not in ('confirmed', 'in_progress'):
                raise ValidationError({'status': f'Cannot cancel booking in "{bk.status}" state.'})
            bk.status = 'cancelled'
            bk.cancelled_at = now
            bk.save(update_fields=['status', 'cancelled_at', 'updated_at'])
            BookingRequest.objects.filter(pk=bk.booking_request_id).update(status='cancelled')
            return bk

        raise ValidationError({'status': f'Unsupported booking status: {target_status}'})

    @staticmethod
    @transaction.atomic
    def submit_review(
        *,
        seeker: User,
        karigor: User,
        rating: int,
        comment: str,
        booking: Booking | None = None,
    ) -> Review:
        if seeker.id == karigor.id:
            raise ValidationError({'karigor_id': 'নিজেকে রিভিউ দেওয়া যাবে না'})
        if rating < 1 or rating > 5:
            raise ValidationError({'rating': 'রেটিং ১ থেকে ৫ এর মধ্যে হতে হবে'})

        if booking is None:
            booking = (
                Booking.objects.select_for_update()
                .filter(
                    seeker=seeker,
                    karigor=karigor,
                    status='completed',
                    review__isnull=True,
                )
                .order_by('-completed_at')
                .first()
            )
            if booking is None:
                raise ValidationError(
                    {'booking': 'রিভিউ দিতে হলে অন্তত একটি সম্পন্ন বুকিং থাকতে হবে'}
                )
        else:
            booking = Booking.objects.select_for_update().get(pk=booking.pk)
            if booking.seeker_id != seeker.id:
                raise PermissionDenied('আপনি শুধুমাত্র নিজের বুকিংয়ে রিভিউ দিতে পারবেন')
            if booking.karigor_id != karigor.id:
                raise ValidationError({'booking': 'Booking does not belong to this provider.'})
            if booking.status != 'completed':
                raise ValidationError({'booking': 'কাজ সম্পন্ন হওয়ার পরেই কেবল রিভিউ দেওয়া যাবে'})
            if hasattr(booking, 'review'):
                raise ValidationError({'booking': 'এই বুকিংয়ের জন্য ইতিমধ্যে রিভিউ দেওয়া হয়েছে'})

        review = Review.objects.create(
            booking=booking,
            booking_request=booking.booking_request,
            seeker=seeker,
            karigor=karigor,
            rating=rating,
            comment=comment.strip(),
        )

        stats = Review.objects.filter(karigor=karigor).aggregate(
            count=Count('id'),
            avg_rating=Avg('rating'),
        )
        kp = ProfileService.ensure_profile_for_role(karigor, 'karigor')
        kp.review_count = stats['count'] or 0
        kp.rating = round(Decimal(str(stats['avg_rating'] or 0)), 2)
        kp.save(update_fields=['review_count', 'rating', 'updated_at'])

        NotificationService.create_notification(
            user=karigor,
            title='নতুন রিভিউ পেয়েছেন',
            body=f'{seeker.name} আপনাকে {rating} স্টার রিভিউ দিয়েছেন।',
            notification_type='review',
            reference_type='review',
            reference_id=review.id,
        )
        return review
