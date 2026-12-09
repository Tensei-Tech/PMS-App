"""
My Station: every officer and staff member sees the active people of their
own station only, with the station head marked.
"""
from rest_framework import status

from apps.authentication.test_security_holes import SecurityTestBase, _officer, _officer_headers, _save_everywhere

STATION = 'Kamptee Police Station'
URL = '/api/auth/my-station/staff/'


def _person(role, designation, station=STATION, account_status='active'):
    off = _officer(role, station=station)
    off.designation = designation
    off.account_status = account_status
    _save_everywhere(off)
    return off


class MyStationStaffTests(SecurityTestBase):
    def setUp(self):
        super().setUp()
        self.head = _person('station_head', 'PI')
        self.psi = _person('officer', 'PSI')
        self.hc = _person('officer', 'HC')
        self.inactive = _person('officer', 'PC', account_status='inactive')
        self.elsewhere = _person('officer', 'PC', station='Mouda Police Station')

    def test_a_head_constable_sees_their_own_station_only(self):
        response = self.client.get(URL, **_officer_headers(self.hc))
        self.assertEqual(response.status_code, status.HTTP_200_OK, response.data)
        self.assertEqual(response.data['station_name'], STATION)
        uids = {p['uid'] for p in response.data['people']}
        self.assertEqual(uids, {self.head.uid, self.psi.uid, self.hc.uid})

    def test_the_station_head_is_marked(self):
        response = self.client.get(URL, **_officer_headers(self.psi))
        heads = [p['uid'] for p in response.data['people'] if p['is_station_head']]
        self.assertEqual(heads, [self.head.uid])
        designations = {p['uid']: p['designation'] for p in response.data['people']}
        self.assertEqual(designations[self.hc.uid], 'HC')

    def test_needs_a_login(self):
        self.assertEqual(self.client.get(URL).status_code, status.HTTP_401_UNAUTHORIZED)
