"""Transactional domain services for service requests, bookings, and reviews."""

from contextlib import contextmanager
from decimal import Decimal
import threading

from django.db import IntegrityError, connection, transaction
from django.db.models import Avg, Count, F
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User
from messaging.services import MessagingService
from notifications.services import NotificationService
from profiles.models import KarigorProfile, SeekerProfile
from profiles.services import ProfileService

from .models import Booking, BookingRequest, Review, ServiceApplication, ServiceRequest

_SR_LOCK_GUARD = threading.Lock()
_SR_LOCKS: dict[int, threading.Lock] = {}
_SQLITE_ACCEPT_LOCK = threading.RLock()


@contextmanager
def sqlite_accept_guard():
    """On SQLite, serialize accept calls before reading ServiceRequest to avoid shared-cache table locks."""
    if connection.vendor != 'sqlite':
        yield
        return
    with _SQLITE_ACCEPT_LOCK:
        yield


@contextmanager
def _sqlite_service_request_lock(sr_id: int):
    """Serialize concurrent transactions on SQLite where select_for_update() is a no-op."""
    if connection.vendor != 'sqlite':
        yield
        return
    with _SR_LOCK_GUARD:
        lock = _SR_LOCKS.setdefault(sr_id, threading.Lock())
    with lock:
        yield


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
        required_skill=None,
        required_skill_name: str = '',
        target_karigor: User | None = None,
        address: str = '',
        division: str = '',
        district: str = '',
        upazila: str = '',
        city: str = '',
        area: str = '',
        latitude: float | None = None,
        longitude: float | None = None,
        budget_amount: Decimal = Decimal('0.00'),
        preferred_time=None,
    ) -> ServiceRequest:
        if target_karigor and target_karigor.id == seeker.id:
            raise ValidationError({'target_karigor': 'আপনি নিজেকে অনুরোধ পাঠাতে পারবেন না'})

        ProfileService.ensure_profile_for_role(seeker, 'seeker')
        skill_label = required_skill_name.strip()
        if required_skill and not skill_label:
            skill_label = required_skill.name_en
        sr = ServiceRequest.objects.create(
            seeker=seeker,
            category=category,
            required_skill=required_skill,
            required_skill_name=skill_label,
            target_karigor=target_karigor,
            title=title.strip() or description.strip()[:80],
            description=description.strip(),
            address=address.strip(),
            division=division.strip(),
            district=district.strip(),
            upazila=upazila.strip(),
            city=city.strip() or district.strip(),
            area=area.strip(),
            latitude=latitude,
            longitude=longitude,
            budget_amount=budget_amount,
            preferred_time=preferred_time,
        )
        SeekerProfile.objects.filter(user=seeker).update(total_requests=F('total_requests') + 1)
        return sr

    @staticmethod
    @transaction.atomic
    def update_service_request(*, service_request: ServiceRequest, actor: User, data: dict) -> ServiceRequest:
        sr = ServiceRequest.objects.select_for_update().get(pk=service_request.pk)
        if actor.id != sr.seeker_id and not actor.is_staff:
            raise PermissionDenied('Only the seeker who created this request can edit it.')
        if sr.status not in ('open', 'pending') or sr.is_archived:
            raise ValidationError({'status': f'Cannot edit service request in "{sr.status}" state.'})

        editable = (
            'title',
            'description',
            'category',
            'required_skill',
            'required_skill_name',
            'address',
            'division',
            'district',
            'upazila',
            'city',
            'area',
            'latitude',
            'longitude',
            'budget_amount',
            'preferred_time',
        )
        for field in editable:
            if field in data:
                val = data[field]
                if isinstance(val, str):
                    val = val.strip()
                setattr(sr, field, val)
        if not sr.city and sr.district:
            sr.city = sr.district
        if 'required_skill' in data and sr.required_skill and not sr.required_skill_name:
            sr.required_skill_name = sr.required_skill.name_en
        sr.save()
        return sr

    @staticmethod
    @transaction.atomic
    def apply_to_service_request(
        *,
        service_request: ServiceRequest,
        karigor: User,
        proposed_amount: Decimal | None = None,
        message: str = '',
        estimated_duration: str = '',
    ) -> ServiceApplication:
        sr = ServiceRequest.objects.select_for_update().get(pk=service_request.pk)

        if sr.seeker_id == karigor.id:
            raise ValidationError({'service_request': 'You cannot apply to your own service request.'})
        if karigor.role != 'karigor' and not hasattr(karigor, 'karigor_profile'):
            raise PermissionDenied('Only Karigor accounts can apply to service requests.')
        if sr.is_archived or sr.status not in ('open', 'pending'):
            raise ValidationError(
                {'service_request': f'Cannot apply to a service request in "{sr.status}" state.'}
            )
        if ServiceApplication.objects.filter(
            service_request=sr, karigor=karigor, status__in=['pending', 'accepted']
        ).exists():
            raise ValidationError(
                {'karigor': 'You have already submitted an active application for this service request.'}
            )

        ProfileService.ensure_profile_for_role(karigor, 'karigor')
        amount = proposed_amount if proposed_amount is not None else sr.budget_amount

        try:
            with transaction.atomic():
                app = ServiceApplication.objects.create(
                    service_request=sr,
                    karigor=karigor,
                    proposed_amount=amount,
                    message=message.strip(),
                    estimated_duration=estimated_duration.strip(),
                    status='pending',
                )
        except IntegrityError as exc:
            raise ValidationError(
                {'karigor': 'You already have an active application for this service request.'}
            ) from exc

        if sr.status == 'open':
            sr.status = 'pending'
            sr.save(update_fields=['status', 'updated_at'])

        NotificationService.create_notification(
            user=sr.seeker,
            title='নতুন কারিগর আবেদন করেছেন',
            body=f'{karigor.name} আপনার "{sr.title or "সেবা অনুরোধ"}" অনুরোধে আবেদন করেছেন।',
            notification_type='service_application',
            reference_type='service_request',
            reference_id=sr.id,
        )
        return app

    @staticmethod
    def accept_service_application(
        *,
        application: ServiceApplication,
        actor: User,
        scheduled_at=None,
        notes: str = '',
    ) -> tuple[ServiceRequest, ServiceApplication, Booking]:
        with _sqlite_service_request_lock(application.service_request_id):
            with transaction.atomic():
                # Always lock ServiceRequest before ServiceApplication to serialize races
                sr = ServiceRequest.objects.select_for_update().get(
                    pk=application.service_request_id
                )

                if actor.id != sr.seeker_id and not actor.is_staff:
                    raise PermissionDenied(
                        'Only the owner of this service request can accept an applicant.'
                    )

                app = ServiceApplication.objects.select_for_update().get(
                    pk=application.pk, service_request=sr
                )

                if actor.id == app.karigor_id:
                    raise ValidationError({'karigor': 'You cannot accept your own application.'})
                if sr.is_archived or sr.status not in ('open', 'pending'):
                    raise ValidationError(
                        {'status': f'Cannot accept applicant when service request is "{sr.status}".'}
                    )
                if app.status != 'pending':
                    raise ValidationError(
                        {'status': f'Cannot accept application in "{app.status}" state.'}
                    )
                if ServiceApplication.objects.filter(service_request=sr, status='accepted').exists():
                    raise ValidationError(
                        {'status': 'A Karigor has already been accepted for this request.'}
                    )
                if Booking.objects.filter(service_request=sr).exclude(status='cancelled').exists():
                    raise ValidationError(
                        {'status': 'An active booking already exists for this request.'}
                    )

                now = timezone.now()

                updated_rows = ServiceRequest.objects.filter(
                    pk=sr.pk, status__in=['open', 'pending'], is_archived=False
                ).update(
                    status='booked',
                    selected_karigor=app.karigor,
                    updated_at=now,
                )
                if updated_rows != 1:
                    raise ValidationError(
                        {'status': 'This service request has already been booked or closed.'}
                    )

                try:
                    with transaction.atomic():
                        app.status = 'accepted'
                        app.responded_at = now
                        app.save(update_fields=['status', 'responded_at', 'updated_at'])

                        other_pending = list(
                            ServiceApplication.objects.select_for_update()
                            .filter(service_request=sr, status='pending')
                            .exclude(pk=app.pk)
                        )
                        if other_pending:
                            ServiceApplication.objects.filter(
                                pk__in=[o.pk for o in other_pending]
                            ).update(status='rejected', responded_at=now, updated_at=now)

                        booking = Booking.objects.create(
                            application=app,
                            service_request=sr,
                            seeker=sr.seeker,
                            karigor=app.karigor,
                            agreed_amount=app.proposed_amount or sr.budget_amount,
                            scheduled_at=scheduled_at or sr.preferred_time,
                            location=sr.address or sr.area or sr.city,
                            status='confirmed',
                            notes=notes.strip(),
                        )
                except IntegrityError as exc:
                    raise ValidationError(
                        {'status': 'Another Karigor was already accepted for this service request.'}
                    ) from exc

                MessagingService.get_or_create_conversation(seeker=sr.seeker, karigor=app.karigor)

                NotificationService.create_notification(
                    user=app.karigor,
                    title='আপনার আবেদন গৃহীত হয়েছে',
                    body=f'{sr.seeker.name} আপনাকে "{sr.title or "সেবা অনুরোধ"}" কাজের জন্য নির্বাচন করেছেন।',
                    notification_type='booking',
                    reference_type='booking',
                    reference_id=booking.id,
                )
                for rejected in other_pending:
                    NotificationService.create_notification(
                        user=rejected.karigor,
                        title='আবেদন নির্বাচিত হয়নি',
                        body=f'"{sr.title or "সেবা অনুরোধ"}" অনুরোধটিতে অন্য একজন কারিগর নির্বাচিত হয়েছেন।',
                        notification_type='service_application',
                        reference_type='service_request',
                        reference_id=sr.id,
                    )

                sr.refresh_from_db()
                return sr, app, booking

    @staticmethod
    @transaction.atomic
    def reject_service_application(*, application: ServiceApplication, actor: User) -> ServiceApplication:
        sr = ServiceRequest.objects.select_for_update().get(pk=application.service_request_id)
        if actor.id != sr.seeker_id and not actor.is_staff:
            raise PermissionDenied('Only the service request owner can reject applicants.')

        app = ServiceApplication.objects.select_for_update().get(pk=application.pk, service_request=sr)
        if app.status != 'pending':
            raise ValidationError({'status': f'Cannot reject application in "{app.status}" state.'})

        now = timezone.now()
        app.status = 'rejected'
        app.responded_at = now
        app.save(update_fields=['status', 'responded_at', 'updated_at'])

        if (
            sr.status == 'pending'
            and not ServiceApplication.objects.filter(service_request=sr, status='pending').exists()
        ):
            sr.status = 'open'
            sr.save(update_fields=['status', 'updated_at'])

        NotificationService.create_notification(
            user=app.karigor,
            title='আবেদন প্রত্যাখ্যাত হয়েছে',
            body=f'"{sr.title or "সেবা অনুরোধ"}" অনুরোধে আপনার আবেদনটি গ্রহণ করা হয়নি।',
            notification_type='service_application',
            reference_type='service_request',
            reference_id=sr.id,
        )
        return app

    @staticmethod
    @transaction.atomic
    def cancel_service_application(*, application: ServiceApplication, actor: User) -> ServiceApplication:
        sr = ServiceRequest.objects.select_for_update().get(pk=application.service_request_id)
        app = ServiceApplication.objects.select_for_update().get(pk=application.pk, service_request=sr)
        if actor.id != app.karigor_id and not actor.is_staff:
            raise PermissionDenied('Only the applicant Karigor can withdraw this application.')
        if app.status != 'pending':
            raise ValidationError({'status': f'Cannot withdraw application in "{app.status}" state.'})

        now = timezone.now()
        app.status = 'cancelled'
        app.responded_at = now
        app.save(update_fields=['status', 'responded_at', 'updated_at'])

        if (
            sr.status == 'pending'
            and not ServiceApplication.objects.filter(service_request=sr, status='pending').exists()
        ):
            sr.status = 'open'
            sr.save(update_fields=['status', 'updated_at'])
        return app

    @staticmethod
    @transaction.atomic
    def transition_service_request(
        *, service_request: ServiceRequest, actor: User, target_status: str
    ) -> ServiceRequest:
        sr = ServiceRequest.objects.select_for_update().get(pk=service_request.pk)
        target = target_status.strip().lower()
        now = timezone.now()

        active_booking = (
            Booking.objects.select_for_update()
            .filter(service_request=sr)
            .exclude(status='cancelled')
            .first()
        )

        if target == 'in_progress':
            if actor.id not in (sr.seeker_id, sr.selected_karigor_id) and not actor.is_staff:
                raise PermissionDenied('Only authorized participants can start work on this request.')
            if sr.status != 'booked':
                raise ValidationError({'status': f'Cannot start request in "{sr.status}" state.'})
            sr.status = 'in_progress'
            sr.save(update_fields=['status', 'updated_at'])
            if active_booking and active_booking.status == 'confirmed':
                active_booking.status = 'in_progress'
                active_booking.started_at = now
                active_booking.save(update_fields=['status', 'started_at', 'updated_at'])
            return sr

        if target == 'completed':
            if actor.id not in (sr.seeker_id, sr.selected_karigor_id) and not actor.is_staff:
                raise PermissionDenied('Only authorized participants can complete this request.')
            if sr.status not in ('booked', 'in_progress'):
                raise ValidationError({'status': f'Cannot complete request in "{sr.status}" state.'})
            sr.status = 'completed'
            sr.completed_at = now
            sr.save(update_fields=['status', 'completed_at', 'updated_at'])
            if active_booking and active_booking.status != 'completed':
                active_booking.status = 'completed'
                active_booking.completed_at = now
                active_booking.save(update_fields=['status', 'completed_at', 'updated_at'])
            SeekerProfile.objects.filter(user_id=sr.seeker_id).update(
                completed_bookings=F('completed_bookings') + 1
            )
            if sr.selected_karigor_id:
                NotificationService.create_notification(
                    user=sr.selected_karigor,
                    title='কাজ সম্পন্ন হয়েছে',
                    body=f'"{sr.title or "সেবা অনুরোধ"}" কাজটি সম্পন্ন হিসেবে চিহ্নিত হয়েছে।',
                    notification_type='booking',
                    reference_type='service_request',
                    reference_id=sr.id,
                )
            return sr

        if target == 'cancelled':
            if actor.id != sr.seeker_id and not actor.is_staff:
                raise PermissionDenied('Only the creator can cancel this service request.')
            if sr.status in ('completed', 'cancelled', 'in_progress'):
                raise ValidationError({'status': f'Cannot cancel request in "{sr.status}" state.'})
            sr.status = 'cancelled'
            sr.cancelled_at = now
            sr.save(update_fields=['status', 'cancelled_at', 'updated_at'])

            ServiceApplication.objects.filter(service_request=sr, status='pending').update(
                status='rejected', responded_at=now, updated_at=now
            )
            if active_booking and active_booking.status not in ('completed', 'cancelled'):
                active_booking.status = 'cancelled'
                active_booking.cancelled_at = now
                active_booking.save(update_fields=['status', 'cancelled_at', 'updated_at'])
            return sr

        raise ValidationError({'status': f'Unsupported service request transition: {target_status}'})

    @staticmethod
    @transaction.atomic
    def archive_service_request(
        *, service_request: ServiceRequest, actor: User, archived: bool = True
    ) -> ServiceRequest:
        sr = ServiceRequest.objects.select_for_update().get(pk=service_request.pk)
        if actor.id != sr.seeker_id and not actor.is_staff:
            raise PermissionDenied('Only the owner can archive this service request.')
        if archived and sr.status not in ('completed', 'cancelled'):
            raise ValidationError(
                {'status': 'Only completed or cancelled service requests can be archived.'}
            )
        sr.is_archived = archived
        sr.archived_at = timezone.now() if archived else None
        sr.save(update_fields=['is_archived', 'archived_at', 'updated_at'])
        return sr

    @staticmethod
    @transaction.atomic
    def delete_service_request(*, service_request: ServiceRequest, actor: User) -> None:
        sr = ServiceRequest.objects.select_for_update().get(pk=service_request.pk)
        if actor.id != sr.seeker_id and not actor.is_staff:
            raise PermissionDenied('Only the owner can delete this service request.')
        if sr.status in ('booked', 'in_progress') or Booking.objects.filter(
            service_request=sr, status__in=['confirmed', 'in_progress']
        ).exists():
            raise ValidationError(
                {'status': 'Active booked or in-progress requests cannot be deleted. Cancel or complete first.'}
            )
        sr.delete()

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
                ServiceRequest.objects.filter(pk=br.service_request_id).update(
                    status='booked', selected_karigor=br.karigor
                )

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
                ServiceRequest.objects.filter(pk=br.service_request_id).update(
                    status='completed', completed_at=now
                )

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
            if bk.booking_request_id:
                BookingRequest.objects.filter(pk=bk.booking_request_id).update(
                    status='completed', completed_at=now
                )
            if bk.service_request_id:
                ServiceRequest.objects.filter(pk=bk.service_request_id).update(
                    status='completed', completed_at=now
                )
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
            if bk.booking_request_id:
                BookingRequest.objects.filter(pk=bk.booking_request_id).update(status='cancelled')
            if bk.service_request_id:
                ServiceRequest.objects.filter(pk=bk.service_request_id).update(
                    status='cancelled', cancelled_at=now
                )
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
