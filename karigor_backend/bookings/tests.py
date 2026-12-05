"""Tests for service requests, booking requests, bookings, verified reviews, and legacy /api/jobs."""

from decimal import Decimal

from rest_framework import status
from rest_framework.test import APITestCase

from bookings.models import Booking
from notifications.models import Notification
from profiles.models import KarigorProfile, SeekerProfile


class BookingsAPITests(APITestCase):
    def setUp(self):
        self.seeker = self.client.post(
            '/api/auth/register',
            {
                'name': 'Rafi Seeker',
                'phone': '01911111111',
                'email': 'seeker@example.com',
                'password': 'pass123',
                'role': 'seeker',
            },
            format='json',
        ).data
        self.karigor = self.client.post(
            '/api/auth/register',
            {
                'name': 'Mizan Karigor',
                'phone': '01922222222',
                'email': 'karigor@example.com',
                'password': 'pass123',
                'role': 'karigor',
            },
            format='json',
        ).data
        self.stranger = self.client.post(
            '/api/auth/register',
            {
                'name': 'Stranger',
                'phone': '01933333333',
                'email': 'stranger@example.com',
                'password': 'pass123',
                'role': 'seeker',
            },
            format='json',
        ).data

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

    def test_service_request_create_and_cancel(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.seeker["access"]}')
        sr = self.client.post(
            '/api/service-requests/',
            {'description': 'Need AC servicing', 'address': 'Dhanmondi', 'budget_amount': 1200},
            format='json',
        )
        self.assertEqual(sr.status_code, status.HTTP_201_CREATED)
        sr_id = sr.data['id']

        cancel = self.client.post(f'/api/service-requests/{sr_id}/cancel/', {}, format='json')
        self.assertEqual(cancel.status_code, status.HTTP_200_OK)
        self.assertEqual(cancel.data['status'], 'cancelled')
