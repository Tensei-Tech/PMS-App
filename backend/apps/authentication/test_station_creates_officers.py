"""
Station Command Panel -> Create Officers: a Station Head creates officers for
their own station, in the ranks below their own: a PI gets API, PSI, ASI / WASI,
HC / WHC, NPC / WNPC and PC / WPC; an API gets the same without API; others get
the four pairs. The new account stays out
of Pending Approvals: it waits on the Station Head's own list
(officers/created-by-me/), where they approve it.
"""
import uuid

from rest_framework import status

from apps.authentication.test_security_holes import SecurityTestBase, _officer, _officer_headers, _save_everywhere
from apps.users.models import OfficerProfile

STATION = 'Shivajinagar Police Station'


class StationCreatesOfficersTests(SecurityTestBase):
    def setUp(self):
        super().setUp()
        self.head = self._head('PI')
        self.state_admin = _officer('state_admin', station='', district='', division='')

    def _head(self, designation):
        head = _officer('station_head', station=STATION)
        head.designation = designation
        _save_everywhere(head)
        return head

    def _create(self, head, designation, station=STATION):
        email = f'o-{uuid.uuid4().hex[:6]}@mh.gov.in'
        response = self.client.post('/api/auth/register/', {
            'email': email, 'password': 'Admin@123', 'full_name': 'Ramesh Patil', 'role_id': 'officer',
            'designation': designation, 'state_code': 'MH', 'district': 'Pune', 'station_name': station,
            'badge_number': 'MH-1244', 'phone': f'9{uuid.uuid4().int % 10**9:09d}',
        }, format='json', **_officer_headers(head))
        return response, email

    def _mine(self, head):
        response = self.client.get('/api/auth/officers/created-by-me/', **_officer_headers(head))
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        return response.data

    def _pending_uids(self, caller):
        response = self.client.get('/api/auth/notifications/pending-approvals/', **_officer_headers(caller))
        return {item['registration_uid'] for item in response.data}

    def test_created_officer_waits_on_the_heads_list_not_in_pending(self):
        response, email = self._create(self.head, 'HC')
        self.assertEqual(response.status_code, status.HTTP_202_ACCEPTED, response.data)
        officer = OfficerProfile.objects.get(email=email)
        self.assertEqual(officer.account_status, 'pending_approval')

        [row] = self._mine(self.head)
        self.assertEqual((row['uid'], row['designation'], row['badge_number'], row['account_status']),
                         (officer.uid, 'HC', 'MH-1244', 'pending_approval'))
        # Where they serve, for the officer details dialog
        self.assertEqual((row['role_id'], row['station_name'], row['district']),
                         ('officer', STATION, 'Pune'))
        self.assertNotIn(officer.uid, self._pending_uids(self.head))
        self.assertNotIn(officer.uid, self._pending_uids(self.state_admin))

        # Approve on the same page
        approve = self.client.post(f'/api/auth/users/{officer.uid}/approve-registration/', {'action': 'approve'},
                                   format='json', **_officer_headers(self.head))
        self.assertEqual(approve.status_code, status.HTTP_200_OK)
        self.assertEqual(self._mine(self.head)[0]['account_status'], 'active')

    def test_list_shows_only_the_heads_own_officers(self):
        other = _officer('station_head', station=STATION)
        self._create(self.head, 'PC')
        self.assertEqual(self._mine(other), [])

    def test_a_pi_head_may_also_create_api_and_psi(self):
        for rank in ('API', 'PSI', 'ASI', 'WHC', 'NPC', 'WPC'):
            response, _ = self._create(self.head, rank)
            self.assertEqual(response.status_code, status.HTTP_202_ACCEPTED, (rank, response.data))

    def test_an_api_head_may_create_psi_but_not_api_or_pi(self):
        head = self._head('API')
        for rank in ('API', 'PI'):
            response, _ = self._create(head, rank)
            self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST, rank)
        for rank in ('PSI', 'ASI'):
            response, _ = self._create(head, rank)
            self.assertEqual(response.status_code, status.HTTP_202_ACCEPTED, (rank, response.data))

    def test_a_psi_head_gets_only_the_four_pairs(self):
        head = self._head('PSI')
        response, _ = self._create(head, 'PSI')
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_gender_and_personal_email_are_saved(self):
        email = f'g-{uuid.uuid4().hex[:6]}@mh.gov.in'
        response = self.client.post('/api/auth/register/', {
            'email': email, 'password': 'Admin@123', 'full_name': 'Sunita Patil', 'role_id': 'officer',
            'designation': 'HC', 'state_code': 'MH', 'district': 'Pune', 'station_name': STATION,
            'gender': 'Female', 'personal_email': ' Sunita.Patil@Gmail.com ',
        }, format='json', **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_202_ACCEPTED, response.data)
        officer = OfficerProfile.objects.get(email=email)
        self.assertEqual((officer.gender, officer.personal_email), ('Female', 'sunita.patil@gmail.com'))

    def test_only_for_the_heads_own_station(self):
        response, _ = self._create(self.head, 'PC', station='Kothrud Police Station')
        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)

    def test_a_self_registered_officer_still_goes_to_pending(self):
        email = f's-{uuid.uuid4().hex[:6]}@mh.gov.in'
        response = self.client.post('/api/auth/register/', {
            'email': email, 'password': 'Admin@123', 'full_name': 'Self Sign-up', 'role_id': 'officer',
            'designation': 'PC', 'state_code': 'MH', 'district': 'Pune', 'station_name': STATION,
        }, format='json')
        self.assertEqual(response.status_code, status.HTTP_202_ACCEPTED, response.data)
        self.assertIn(OfficerProfile.objects.get(email=email).uid, self._pending_uids(self.head))
