"""
Officer Details: a Station Head edits an officer of their own station (only
mobile, personal email, role and rank), sets a new password, deactivates and
activates the account, and asks for a transfer. A deactivated officer can't
sign in and is turned away on their next request until activated again.
"""
from django.contrib.auth.hashers import make_password
from rest_framework import status

from apps.core.tenancy import TenantContext
from apps.authentication.test_security_holes import SecurityTestBase, _officer, _officer_headers, _save_everywhere
from apps.stations.models import PoliceStation
from apps.users.models import OfficerProfile, TransferRequest

STATION = 'Shivajinagar Police Station'


class StationOfficerActionsTests(SecurityTestBase):
    def setUp(self):
        super().setUp()
        self.head = _officer('station_head', station=STATION)
        self.head.designation = 'PI'
        _save_everywhere(self.head)
        self.officer = _officer('officer', station=STATION)
        self.officer.designation = 'PC'
        self.officer.phone = '9000000001'
        _save_everywhere(self.officer)

    def _url(self, suffix='', uid=None):
        return f'/api/auth/officers/{uid or self.officer.uid}/{suffix}'

    def _fresh(self):
        return OfficerProfile.objects.get(uid=self.officer.uid)

    # Edit
    def test_edit_changes_only_mobile_personal_email_role_and_rank(self):
        response = self.client.patch(self._url(), {
            'phone': '98765 43210', 'personal_email': ' Ravi@Gmail.com ', 'role_id': 'officer',
            'designation': 'psi', 'name': 'Hacked', 'email': 'other@mh.gov.in', 'station_name': 'Elsewhere',
        }, format='json', **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_200_OK, response.data)
        off = self._fresh()
        self.assertEqual((off.phone, off.personal_email, off.role_id, off.designation),
                         ('9876543210', 'ravi@gmail.com', 'officer', 'PSI'))
        # Everything else stays
        self.assertEqual((off.name, off.email, off.station_name), (self.officer.name, self.officer.email, STATION))

    def test_edit_checks_each_value(self):
        for body, field in (({'phone': '12345'}, 'phone'), ({'personal_email': 'not-an-email'}, 'personal_email'),
                            ({'role_id': 'station_head'}, 'role_id'), ({'designation': 'PI'}, 'designation')):
            response = self.client.patch(self._url(), body, format='json', **_officer_headers(self.head))
            self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST, body)
            self.assertIn(field, response.data['errors'])

    def test_edit_refuses_a_mobile_another_account_uses(self):
        other = _officer('officer', station=STATION)
        other.phone = '9111111111'
        _save_everywhere(other)
        response = self.client.patch(self._url(), {'phone': '9111111111'}, format='json', **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    # Who may act
    def test_only_the_officers_own_station_head(self):
        other_head = _officer('station_head', station='Kothrud Police Station')
        colleague = _officer('officer', station=STATION)
        for caller in (other_head, colleague):
            response = self.client.patch(self._url(), {'phone': '9876543210'}, format='json',
                                         **_officer_headers(caller))
            self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)
        # Not on another head, nor on themselves
        second_head = _officer('station_head', station=STATION)
        for uid in (second_head.uid, self.head.uid):
            response = self.client.post(self._url('status/', uid=uid), {'action': 'deactivate'}, format='json',
                                        **_officer_headers(self.head))
            self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN, uid)

    # Password
    def test_set_password(self):
        response = self.client.post(self._url('password/'), {'password': 'short'}, format='json',
                                    **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        response = self.client.post(self._url('password/'), {'password': 'Newpass@123'}, format='json',
                                    **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_200_OK, response.data)
        self.assertTrue(self._fresh().check_password('Newpass@123'))

    # Deactivate / activate
    def test_deactivated_officer_is_turned_away_until_activated(self):
        self.officer.password = make_password('Admin@123')
        _save_everywhere(self.officer)
        me = '/api/users/me/'
        self.assertEqual(self.client.get(me, **_officer_headers(self.officer)).status_code, status.HTTP_200_OK)

        response = self.client.post(self._url('status/'), {'action': 'deactivate'}, format='json',
                                    **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_200_OK, response.data)
        self.assertEqual(self._fresh().account_status, 'inactive')
        # Signed out at once (the cached login is dropped) and can't sign in
        self.assertEqual(self.client.get(me, **_officer_headers(self.officer)).status_code,
                         status.HTTP_401_UNAUTHORIZED)
        login = self.client.post('/api/auth/login/', {'email': self.officer.email, 'password': 'Admin@123'},
                                 format='json')
        self.assertEqual(login.status_code, status.HTTP_403_FORBIDDEN)
        self.assertIn('deactivated', login.data['error'])

        response = self.client.post(self._url('status/'), {'action': 'activate'}, format='json',
                                    **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_200_OK, response.data)
        self.assertEqual(self._fresh().account_status, 'active')
        self.assertEqual(self.client.get(me, **_officer_headers(self.officer)).status_code, status.HTTP_200_OK)

    def test_activate_does_not_approve_a_pending_sign_up(self):
        pending = _officer('officer', station=STATION, status_='pending_approval')
        response = self.client.post(self._url('status/', uid=pending.uid), {'action': 'activate'}, format='json',
                                    **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    # Transfer
    def test_transfer_waits_for_the_receiving_station(self):
        PoliceStation.objects.create(station_id='PS-KOTH', station_name='Kothrud Police Station', district_name='Pune')
        url = self._url('transfer/')
        for body in ({}, {'to_station_name': STATION}, {'to_station_name': 'Nowhere Police Station'}):
            response = self.client.post(url, body, format='json', **_officer_headers(self.head))
            self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST, body)

        response = self.client.post(url, {'to_station_name': 'kothrud police station', 'reason': 'Order 12/2026'},
                                    format='json', **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_201_CREATED, response.data)
        # The request saves it in the state's schema; read it there (on PostgreSQL
        # the test itself runs in public).
        with TenantContext('maharashtra'):
            transfer = TransferRequest.objects.get(requested_by_uid=self.officer.uid)
        self.assertEqual((transfer.status, transfer.from_station_name, transfer.to_station_name, transfer.to_district,
                          transfer.reason), ('pending', STATION, 'Kothrud Police Station', 'Pune', 'Order 12/2026'))
        # The officer stays here until it is approved, and one request at a time
        self.assertEqual(self._fresh().station_name, STATION)
        again = self.client.post(url, {'to_station_name': 'Kothrud Police Station'}, format='json',
                                 **_officer_headers(self.head))
        self.assertEqual(again.status_code, status.HTTP_400_BAD_REQUEST)

    def test_created_by_me_still_lists_and_other_officers_routes_still_work(self):
        # officers/<uid>/ must not catch the fixed officers/... routes
        self.assertEqual(self.client.get('/api/auth/officers/created-by-me/',
                                         **_officer_headers(self.head)).status_code, status.HTTP_200_OK)
        self.assertNotEqual(self.client.get('/api/auth/officers/notifications/',
                                            **_officer_headers(self.head)).status_code,
                            status.HTTP_405_METHOD_NOT_ALLOWED)
