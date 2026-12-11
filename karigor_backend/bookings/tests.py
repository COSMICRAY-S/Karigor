"""Tests for Phase 4 marketplace, service requests, applications, concurrency, bookings, and reviews."""

from concurrent.futures import ThreadPoolExecutor
from decimal import Decimal
import shutil
import tempfile

from django.db import IntegrityError, connections
from django.test import TransactionTestCase, override_settings
from rest_framework import status
from rest_framework.test import APIClient, APITestCase

from accounts.models import User
from bookings.models import Booking, ServiceApplication, ServiceRequest
from messaging.models import Conversation
from notifications.models import Notification
from profiles.models import KarigorProfile, SeekerProfile, ServiceCategory, Skill
from profiles.tests import _make_test_png, _register_and_verify


@override_settings(
    DEBUG=True,
    EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend',
    AUTH_REQUIRE_VERIFICATION=True,
)
class BookingsAPITests(APITestCase):
    def setUp(self):
        self.seeker = _register_and_verify(
            self.client, name='Rafi Seeker', email='seeker@example.com', role='seeker', device_id='ds'
        )
        self.karigor = _register_and_verify(
            self.client, name='Mizan Karigor', email='karigor@example.com', role='karigor', device_id='dk'
        )
        self.karigor2 = _register_and_verify(
            self.client, name='Kamal Karigor', email='karigor2@example.com', role='karigor', device_id='dk2'
        )
        self.stranger = _register_and_verify(
            self.client, name='Stranger', email='stranger@example.com', role='seeker', device_id='dx'
        )

    def test_full_job_booking_and_verified_review_lifecycle(self):
        # Seeker creates legacy job request
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        job_res = self.client.post(
            '/api/jobs',
            {
                'karigor_id': self.karigor['user']['id'],
                'description': 'Kitchen sink pipe leaking',
                'location': 'Mirpur 10',
                'amount': 650,
            },
            format='json',
        )
        self.assertEqual(job_res.status_code, status.HTTP_201_CREATED)
        job_id = job_res.data['id']

        # Review before completion is rejected
        early_rev = self.client.post(
            f'/api/providers/{self.karigor["user"]["id"]}/reviews',
            {'rating': 5, 'comment': 'Too early'},
            format='json',
        )
        self.assertEqual(early_rev.status_code, status.HTTP_400_BAD_REQUEST)

        # Stranger cannot view seeker or karigor jobs
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.stranger["access"]}')
        self.assertEqual(
            self.client.get(f'/api/jobs/seeker/{self.seeker["user"]["id"]}').status_code,
            status.HTTP_403_FORBIDDEN,
        )

        # Seeker cannot accept their own request
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        self.assertEqual(
            self.client.put(f'/api/jobs/{job_id}/status', {'status': 'accepted'}, format='json').status_code,
            status.HTTP_403_FORBIDDEN,
        )

        # Karigor accepts -> Booking created + Notification sent
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.karigor["access"]}')
        acc = self.client.put(f'/api/jobs/{job_id}/status', {'status': 'accepted'}, format='json')
        self.assertEqual(acc.status_code, status.HTTP_200_OK)
        self.assertEqual(Booking.objects.count(), 1)
        booking = Booking.objects.first()
        self.assertEqual(booking.status, 'confirmed')
        self.assertEqual(booking.agreed_amount, Decimal('650.00'))

        # Complete via Booking endpoint
        comp = self.client.post(f'/api/bookings/{booking.id}/complete/', {}, format='json')
        self.assertEqual(comp.status_code, status.HTTP_200_OK)
        self.assertEqual(comp.data['status'], 'completed')

        sp = SeekerProfile.objects.get(user_id=self.seeker['user']['id'])
        self.assertEqual(sp.completed_bookings, 1)

        # Seeker submits verified review
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        rev_res = self.client.post(
            f'/api/providers/{self.karigor["user"]["id"]}/reviews',
            {'rating': 4, 'comment': 'Quick and neat repair!'},
            format='json',
        )
        self.assertEqual(rev_res.status_code, status.HTTP_201_CREATED)

        kp = KarigorProfile.objects.get(user_id=self.karigor['user']['id'])
        self.assertEqual(kp.review_count, 1)
        self.assertEqual(kp.rating, Decimal('4.00'))
        self.assertGreaterEqual(Notification.objects.filter(user_id=self.karigor['user']['id']).count(), 2)

        # Duplicate review for same completed booking is blocked
        dup_rev = self.client.post(
            f'/api/providers/{self.karigor["user"]["id"]}/reviews',
            {'rating': 5, 'comment': 'Second try'},
            format='json',
        )
        self.assertEqual(dup_rev.status_code, status.HTTP_400_BAD_REQUEST)

    def test_service_request_create_edit_images_cancel_and_archive(self):
        cat = ServiceCategory.objects.filter(slug='plumber').first()
        skill = Skill.objects.filter(category=cat).first() if cat else None

        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        sr = self.client.post(
            '/api/service-requests/',
            {
                'title': 'Need AC servicing',
                'description': 'Bedroom split AC is not cooling well.',
                'category': cat.id if cat else None,
                'required_skill': skill.id if skill else None,
                'address': 'Road 5, Dhanmondi',
                'city': 'Dhaka',
                'area': 'Dhanmondi',
                'budget_amount': 1200,
            },
            format='json',
        )
        self.assertEqual(sr.status_code, status.HTTP_201_CREATED)
        self.assertEqual(sr.data['status'], 'open')
        sr_id = sr.data['id']

        # Edit open request by owner
        edit = self.client.patch(
            f'/api/service-requests/{sr_id}/',
            {'title': 'Urgent AC cooling fix', 'budget_amount': 1500},
            format='json',
        )
        self.assertEqual(edit.status_code, status.HTTP_200_OK)
        self.assertEqual(edit.data['title'], 'Urgent AC cooling fix')

        # Upload and delete image
        tmp_media = tempfile.mkdtemp()
        try:
            with override_settings(MEDIA_ROOT=tmp_media):
                up = self.client.post(
                    f'/api/service-requests/{sr_id}/images/',
                    {'image': _make_test_png('ac.png'), 'caption': 'AC unit'},
                    format='multipart',
                )
                self.assertEqual(up.status_code, status.HTTP_201_CREATED)
                img_id = up.data['id']
                del_img = self.client.delete(f'/api/service-requests/{sr_id}/images/{img_id}/')
                self.assertEqual(del_img.status_code, status.HTTP_204_NO_CONTENT)
        finally:
            shutil.rmtree(tmp_media, ignore_errors=True)

        # Stranger cannot edit or cancel
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.stranger["access"]}')
        self.assertEqual(
            self.client.patch(f'/api/service-requests/{sr_id}/', {'title': 'Hack'}, format='json').status_code,
            status.HTTP_403_FORBIDDEN,
        )
        self.assertEqual(
            self.client.post(f'/api/service-requests/{sr_id}/cancel/', {}, format='json').status_code,
            status.HTTP_403_FORBIDDEN,
        )

        # Owner cannot archive while open
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        self.assertEqual(
            self.client.post(f'/api/service-requests/{sr_id}/archive/', {}, format='json').status_code,
            status.HTTP_400_BAD_REQUEST,
        )

        # Cancel, then archive, then delete
        cancel = self.client.post(f'/api/service-requests/{sr_id}/cancel/', {}, format='json')
        self.assertEqual(cancel.status_code, status.HTTP_200_OK)
        self.assertEqual(cancel.data['status'], 'cancelled')

        arch = self.client.post(f'/api/service-requests/{sr_id}/archive/', {}, format='json')
        self.assertEqual(arch.status_code, status.HTTP_200_OK)
        self.assertTrue(arch.data['is_archived'])

        deleted = self.client.delete(f'/api/service-requests/{sr_id}/')
        self.assertEqual(deleted.status_code, status.HTTP_204_NO_CONTENT)

    def test_application_selection_permissions_and_booking_workflow(self):
        cat = ServiceCategory.objects.filter(slug='plumber').first()
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        sr = self.client.post(
            '/api/service-requests/',
            {
                'title': 'Bathroom pipe replacement',
                'description': 'Water leaking behind wash basin.',
                'category': cat.id if cat else None,
                'address': 'Mirpur 10',
                'city': 'Dhaka',
                'area': 'Mirpur 10',
                'budget_amount': 900,
            },
            format='json',
        )
        self.assertEqual(sr.status_code, status.HTTP_201_CREATED)
        sr_id = sr.data['id']

        # Pure seeker account cannot apply as a Karigor
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.stranger["access"]}')
        seeker_apply = self.client.post(
            f'/api/service-requests/{sr_id}/apply/',
            {'proposed_amount': 800, 'message': 'I want to apply'},
            format='json',
        )
        self.assertEqual(seeker_apply.status_code, status.HTTP_403_FORBIDDEN)

        # Karigor 1 browses and filters open requests
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.karigor["access"]}')
        feed = self.client.get('/api/service-requests/?status=open&location=Mirpur')
        self.assertEqual(feed.status_code, status.HTTP_200_OK)
        self.assertEqual(feed.data['count'], 1)

        # Karigor 1 applies
        app1 = self.client.post(
            f'/api/service-requests/{sr_id}/apply/',
            {'proposed_amount': 850, 'message': 'Can fix in 1 hour', 'estimated_duration': '1 hour'},
            format='json',
        )
        self.assertEqual(app1.status_code, status.HTTP_201_CREATED)
        app1_id = app1.data['id']

        # Duplicate active application by Karigor 1 is blocked
        dup_app1 = self.client.post(
            f'/api/service-requests/{sr_id}/apply/',
            {'proposed_amount': 800, 'message': 'Applying twice'},
            format='json',
        )
        self.assertEqual(dup_app1.status_code, status.HTTP_400_BAD_REQUEST)

        # Karigor 1 cannot view all applicants for the request
        self.assertEqual(
            self.client.get(f'/api/service-requests/{sr_id}/applications/').status_code,
            status.HTTP_403_FORBIDDEN,
        )

        # Karigor 1 cannot accept their own application
        self.assertEqual(
            self.client.post(f'/api/service-applications/{app1_id}/accept/', {}, format='json').status_code,
            status.HTTP_403_FORBIDDEN,
        )

        # Karigor 2 also applies while request is pending
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.karigor2["access"]}')
        app2 = self.client.post(
            f'/api/service-requests/{sr_id}/apply/',
            {'proposed_amount': 950, 'message': 'Available today'},
            format='json',
        )
        self.assertEqual(app2.status_code, status.HTTP_201_CREATED)
        app2_id = app2.data['id']

        # Unauthorized stranger cannot view applicants or accept
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.stranger["access"]}')
        self.assertEqual(
            self.client.get(f'/api/service-requests/{sr_id}/applications/').status_code,
            status.HTTP_403_FORBIDDEN,
        )
        self.assertEqual(
            self.client.post(f'/api/service-applications/{app1_id}/accept/', {}, format='json').status_code,
            status.HTTP_403_FORBIDDEN,
        )

        # Seeker views all applicants
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        apps_res = self.client.get(f'/api/service-requests/{sr_id}/applications/')
        self.assertEqual(apps_res.status_code, status.HTTP_200_OK)
        self.assertEqual(len(apps_res.data), 2)

        # Seeker accepts Karigor 1
        acc_res = self.client.post(f'/api/service-applications/{app1_id}/accept/', {}, format='json')
        self.assertEqual(acc_res.status_code, status.HTTP_200_OK)
        self.assertEqual(acc_res.data['service_request']['status'], 'booked')
        self.assertEqual(acc_res.data['service_request']['selected_karigor'], self.karigor['user']['id'])
        self.assertEqual(acc_res.data['application']['status'], 'accepted')
        booking_id = acc_res.data['booking']['id']

        # Other applicant (Karigor 2) is automatically rejected
        app2_obj = ServiceApplication.objects.get(pk=app2_id)
        self.assertEqual(app2_obj.status, 'rejected')

        # Conversation between Seeker and selected Karigor was initialized
        self.assertTrue(
            Conversation.objects.filter(
                seeker_id=self.seeker['user']['id'], karigor_id=self.karigor['user']['id']
            ).exists()
        )

        # Accepting app2 after booking is blocked
        self.assertEqual(
            self.client.post(f'/api/service-applications/{app2_id}/accept/', {}, format='json').status_code,
            status.HTTP_400_BAD_REQUEST,
        )

        # Another Karigor cannot apply once booked
        k3 = _register_and_verify(
            self.client, name='K3', email='k3@example.com', role='karigor', device_id='dk3'
        )
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {k3["access"]}')
        late_apply = self.client.post(
            f'/api/service-requests/{sr_id}/apply/',
            {'proposed_amount': 700},
            format='json',
        )
        self.assertEqual(late_apply.status_code, status.HTTP_400_BAD_REQUEST)

        # Active booked request cannot be edited or deleted
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        self.assertEqual(
            self.client.patch(f'/api/service-requests/{sr_id}/', {'title': 'Nope'}, format='json').status_code,
            status.HTTP_400_BAD_REQUEST,
        )
        self.assertEqual(
            self.client.delete(f'/api/service-requests/{sr_id}/').status_code,
            status.HTTP_400_BAD_REQUEST,
        )

        # Progress workflow: BOOKED -> IN_PROGRESS -> COMPLETED
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.karigor["access"]}')
        start_res = self.client.post(f'/api/bookings/{booking_id}/start/', {}, format='json')
        self.assertEqual(start_res.status_code, status.HTTP_200_OK)
        self.assertEqual(start_res.data['status'], 'in_progress')
        self.assertEqual(ServiceRequest.objects.get(pk=sr_id).status, 'in_progress')

        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        comp_res = self.client.post(f'/api/service-requests/{sr_id}/complete/', {}, format='json')
        self.assertEqual(comp_res.status_code, status.HTTP_200_OK)
        self.assertEqual(comp_res.data['status'], 'completed')
        self.assertEqual(Booking.objects.get(pk=booking_id).status, 'completed')

        # Seeker can review completed booking and archive completed request
        rev_res = self.client.post(
            f'/api/bookings/{booking_id}/review/',
            {'rating': 5, 'comment': 'Excellent plumbing work!'},
            format='json',
        )
        self.assertEqual(rev_res.status_code, status.HTTP_201_CREATED)

        arch_res = self.client.post(f'/api/service-requests/{sr_id}/archive/', {}, format='json')
        self.assertEqual(arch_res.status_code, status.HTTP_200_OK)
        self.assertTrue(arch_res.data['is_archived'])

    def test_karigor_can_withdraw_pending_application(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        sr = self.client.post(
            '/api/service-requests/',
            {'title': 'Door hinge repair', 'description': 'Wooden door loose', 'budget_amount': 400},
            format='json',
        )
        sr_id = sr.data['id']

        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.karigor["access"]}')
        app = self.client.post(
            f'/api/service-requests/{sr_id}/apply/',
            {'proposed_amount': 400},
            format='json',
        )
        app_id = app.data['id']
        self.assertEqual(ServiceRequest.objects.get(pk=sr_id).status, 'pending')

        cancel = self.client.post(f'/api/service-applications/{app_id}/cancel/', {}, format='json')
        self.assertEqual(cancel.status_code, status.HTTP_200_OK)
        self.assertEqual(cancel.data['status'], 'cancelled')
        self.assertEqual(ServiceRequest.objects.get(pk=sr_id).status, 'open')

    def test_edit_service_request_updates_bangladesh_location_and_masks_pending_address(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        sr = self.client.post(
            '/api/service-requests/',
            {
                'title': 'Water pump wiring',
                'description': 'Pump starter trip issue',
                'address': 'Flat 4A, House 19',
                'division': 'Dhaka',
                'district': 'Dhaka',
                'upazila': 'Mirpur',
                'area': 'Mirpur 10',
                'budget_amount': 1200,
            },
            format='json',
        )
        self.assertEqual(sr.status_code, status.HTTP_201_CREATED)
        sr_id = sr.data['id']

        edited = self.client.patch(
            f'/api/service-requests/{sr_id}/',
            {
                'division': 'Chattogram',
                'district': 'Chattogram',
                'upazila': 'Kotwali',
                'area': 'GEC Circle',
            },
            format='json',
        )
        self.assertEqual(edited.status_code, status.HTTP_200_OK)
        self.assertEqual(edited.data['division'], 'Chattogram')
        self.assertEqual(edited.data['district'], 'Chattogram')
        self.assertEqual(edited.data['upazila'], 'Kotwali')
        self.assertEqual(edited.data['area'], 'GEC Circle')

        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.karigor["access"]}')
        applied = self.client.post(
            f'/api/service-requests/{sr_id}/apply/',
            {'proposed_amount': 1100, 'message': 'Ready today'},
            format='json',
        )
        self.assertEqual(applied.status_code, status.HTTP_201_CREATED)
        self.assertNotIn('Flat 4A', applied.data['service_request_location'])
        self.assertIn('GEC Circle', applied.data['service_request_location'])


@override_settings(
    DEBUG=True,
    EMAIL_BACKEND='django.core.mail.backends.locmem.EmailBackend',
    AUTH_REQUIRE_VERIFICATION=True,
)
class ConcurrentBookingAcceptanceTests(TransactionTestCase):
    def test_concurrent_acceptance_allows_only_one_karigor(self):
        setup_client = APIClient()
        seeker = _register_and_verify(
            setup_client, name='Concurrent Seeker', email='cs@example.com', role='seeker', device_id='dcs'
        )
        k1 = _register_and_verify(
            setup_client, name='Concurrent K1', email='ck1@example.com', role='karigor', device_id='dck1'
        )
        k2 = _register_and_verify(
            setup_client, name='Concurrent K2', email='ck2@example.com', role='karigor', device_id='dck2'
        )

        setup_client.credentials(HTTP_AUTHORIZATION=f'Bearer {seeker["access"]}')
        sr = setup_client.post(
            '/api/service-requests/',
            {'title': 'Concurrent test job', 'description': 'Wiring fix needed', 'budget_amount': 1000},
            format='json',
        )
        sr_id = sr.data['id']

        setup_client.credentials(HTTP_AUTHORIZATION=f'Bearer {k1["access"]}')
        app1 = setup_client.post(f'/api/service-requests/{sr_id}/apply/', {'proposed_amount': 900}, format='json')
        setup_client.credentials(HTTP_AUTHORIZATION=f'Bearer {k2["access"]}')
        app2 = setup_client.post(f'/api/service-requests/{sr_id}/apply/', {'proposed_amount': 950}, format='json')

        app1_id = app1.data['id']
        app2_id = app2.data['id']

        def accept_in_thread(app_id: int) -> int:
            connections.close_all()
            c = APIClient()
            c.credentials(HTTP_AUTHORIZATION=f'Bearer {seeker["access"]}')
            try:
                res = c.post(f'/api/service-applications/{app_id}/accept/', {}, format='json')
                return res.status_code
            finally:
                connections.close_all()

        with ThreadPoolExecutor(max_workers=2) as pool:
            f1 = pool.submit(accept_in_thread, app1_id)
            f2 = pool.submit(accept_in_thread, app2_id)
            codes = [f1.result(), f2.result()]

        self.assertEqual(codes.count(200), 1, f'Expected exactly one 200 acceptance, got {codes}')
        self.assertEqual(codes.count(400), 1, f'Expected exactly one 400 rejection, got {codes}')
        self.assertEqual(ServiceApplication.objects.filter(service_request_id=sr_id, status='accepted').count(), 1)
        self.assertEqual(ServiceApplication.objects.filter(service_request_id=sr_id, status='rejected').count(), 1)
        self.assertEqual(Booking.objects.filter(service_request_id=sr_id).exclude(status='cancelled').count(), 1)

        # Verify database constraint prevents a second accepted application directly at DB layer
        with self.assertRaises(IntegrityError):
            ServiceApplication.objects.create(
                service_request_id=sr_id,
                karigor_id=k2['user']['id'],
                proposed_amount=Decimal('950.00'),
                status='accepted',
            )
