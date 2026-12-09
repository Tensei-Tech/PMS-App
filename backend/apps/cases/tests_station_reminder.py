"""
Send Reminder from a Station Head: they choose officers and staff of their own
station (only active ones are offered), and only the chosen officers get the
reminder in their inbox. A reminder to the whole station still reaches all.
"""
from unittest import mock

from rest_framework import status

from apps.authentication.test_security_holes import SecurityTestBase, _officer, _officer_headers

STATION = 'Shivajinagar Police Station'
RECIPIENTS = '/api/cases/broadcasts/recipients/'
SEND = '/api/cases/broadcasts/send/'
INBOX = '/api/cases/reminders/inbox/'


@mock.patch('apps.cases.views.check_dynamic_permission', lambda user, perm: perm == 'reminder:send')
class StationReminderTests(SecurityTestBase):
    def setUp(self):
        super().setUp()
        self.head = _officer('station_head', station=STATION)
        self.a = _officer('officer', station=STATION)
        self.b = _officer('officer', station=STATION)
        self.inactive = _officer('officer', station=STATION, status_='inactive')
        self.pending = _officer('officer', station=STATION, status_='pending_approval')
        self.elsewhere = _officer('officer', station='Kothrud Police Station')

    def _inbox(self, officer):
        response = self.client.get(INBOX, **_officer_headers(officer))
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        return [r['message'] for r in response.data['results'] if r['kind'] == 'broadcast']

    def test_recipients_are_the_active_officers_of_the_heads_station(self):
        response = self.client.get(RECIPIENTS, **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual({r['uid'] for r in response.data}, {self.a.uid, self.b.uid})

    def test_an_officer_gets_no_recipients(self):
        response = self.client.get(RECIPIENTS, **_officer_headers(self.a))
        self.assertEqual(response.data, [])

    def test_only_the_chosen_officers_get_the_reminder(self):
        response = self.client.post(SEND, {'type': 'Reminder', 'message': 'Submit charge sheets',
                                           'recipient_uids': [self.a.uid]},
                                    format='json', **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_201_CREATED, response.data)
        self.assertEqual(response.data['sent_to'], 1)
        self.assertEqual(self._inbox(self.a), ['Submit charge sheets'])
        self.assertEqual(self._inbox(self.b), [])
        self.assertEqual(self._inbox(self.head), [])

    def test_a_reminder_to_the_whole_station_still_reaches_everyone(self):
        response = self.client.post(SEND, {'type': 'Reminder', 'message': 'Parade at 8'},
                                    format='json', **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_201_CREATED, response.data)
        self.assertEqual(self._inbox(self.a), ['Parade at 8'])
        self.assertEqual(self._inbox(self.b), ['Parade at 8'])

    def test_refuses_officers_outside_the_list(self):
        for uid in (self.elsewhere.uid, self.inactive.uid, self.pending.uid, self.head.uid, 'nobody'):
            response = self.client.post(SEND, {'type': 'Reminder', 'message': 'x', 'recipient_uids': [self.a.uid, uid]},
                                        format='json', **_officer_headers(self.head))
            self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST, uid)
        self.assertEqual(self._inbox(self.a), [])

    def test_needs_at_least_one_officer(self):
        response = self.client.post(SEND, {'type': 'Reminder', 'message': 'x', 'recipient_uids': []},
                                    format='json', **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_only_a_station_head_chooses_recipients(self):
        response = self.client.post(SEND, {'type': 'Reminder', 'message': 'x', 'recipient_uids': [self.b.uid]},
                                    format='json', **_officer_headers(self.a))
        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)
        response = self.client.post(SEND, {'type': 'Alert', 'message': 'x', 'recipient_uids': [self.a.uid]},
                                    format='json', **_officer_headers(self.head))
        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)
