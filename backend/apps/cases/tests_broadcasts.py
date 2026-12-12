from django.test import TestCase

from apps.cases.views import _broadcasts_for, _unique_broadcasts
from apps.users.models import NotificationRecord, OfficerProfile


class BroadcastInboxTests(TestCase):
    """A station broadcast shows once in each officer's reminders."""

    def _inbox(self, officer):
        return _unique_broadcasts(NotificationRecord.objects.filter(
            _broadcasts_for(officer)).order_by('-created_at'))

    def test_each_broadcast_shows_once(self):
        station = 'Kamptee Police Station'
        # An older broadcast: one copy per officer of the station
        for uid in ['o1', 'o2', 'o3']:
            NotificationRecord.objects.create(
                title='Reminder from Kamptee PI (PI)', body='jn', category='broadcast_reminder',
                registration_uid='pi', target_user_uid=uid, target_station_name=station, status='sent')
        # Today's broadcast: one row for the whole station
        NotificationRecord.objects.create(
            title='Station Alert from Kamptee PI (PI)', body='Check the gate', category='broadcast_alert',
            registration_uid='pi', target_station_name=station, status='sent')
        # The same broadcast saved twice
        for _ in range(2):
            NotificationRecord.objects.create(
                title='Station Reminder from Kamptee PI (PI)', body='Night patrol', category='broadcast_reminder',
                registration_uid='pi', target_station_name=station, status='sent')

        officer = OfficerProfile(uid='o2', role_id='officer', station_name=station)
        self.assertEqual(sorted(n.body for n in self._inbox(officer)), ['Check the gate', 'Night patrol', 'jn'])

        # An officer the old copies were not addressed to sees only the station-wide ones
        newcomer = OfficerProfile(uid='o9', role_id='officer', station_name=station)
        self.assertEqual(sorted(n.body for n in self._inbox(newcomer)), ['Check the gate', 'Night patrol'])

        # The sender does not get their own broadcast
        sender = OfficerProfile(uid='pi', role_id='officer', station_name=station)
        self.assertEqual(self._inbox(sender), [])
