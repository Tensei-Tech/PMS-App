"""
A case is edited by the officer who created it, or by the head of its station
(whatever their rank: PI, API or PSI). Other officers of the station and admins
above it (district, master) open it read-only. Only the creator deletes it.
"""
import jwt

from django.conf import settings
from django.core.cache import cache
from django.test import TestCase
from rest_framework.test import APIClient

from apps.cases.models import CaseRecord
from apps.crimetab.case_access import can_delete_case, can_edit_case
from apps.public_master.models import Permission, Role, RolePermission, StateRegistry
from apps.stations.models import PoliceStation
from apps.users.models import OfficerProfile


class CaseEditCreatorOnlyTests(TestCase):
    def setUp(self):
        cache.clear()
        StateRegistry.objects.create(state_code='MH', state_name='Maharashtra', schema_name='maharashtra',
                                     is_active=True)
        for rid, level in (('officer', 'station'), ('station_head', 'station'),
                           ('district_admin', 'district'), ('master_admin', 'global')):
            role, _ = Role.objects.get_or_create(id=rid, defaults={'name': rid, 'level': level})
            for pid in ('case:create', 'case:edit', 'case:edit_station', 'case:delete'):
                perm, _ = Permission.objects.get_or_create(id=pid, defaults={'module': 'case'})
                RolePermission.objects.get_or_create(role=role, permission=perm, defaults={'is_granted': True})
        PoliceStation.objects.create(station_name='Butibori', district_name='Nagpur')

        self.creator = self._officer('creator', 'Butibori')
        self.colleague = self._officer('colleague', 'Butibori')
        self.head = self._officer('head', 'Butibori', role='station_head')
        self.district = self._officer('nagpur', '', role='district_admin', district='Nagpur')
        self.master = self._officer('master', '', role='master_admin')

        self.case = CaseRecord.objects.create(id='case-1', module_key='murder', title='ORIGINAL',
                                              case_number='CR/1', station_name='Butibori',
                                              created_by='creator')

    def tearDown(self):
        cache.clear()

    def _officer(self, uid, station, role='officer', district=''):
        return OfficerProfile.objects.create(uid=uid, email=f'{uid}@x.in', name=uid, station_name=station,
                                             role_id=role, district=district, account_status='active')

    def _client(self, officer):
        client = APIClient()
        token = jwt.encode({'uid': officer.uid, 'state_code': 'MH', 'user_type': 'officer'},
                           settings.SECRET_KEY, algorithm='HS256')
        client.credentials(HTTP_X_STATE_CODE='MH', HTTP_AUTHORIZATION=f'Bearer {token}')
        return client

    def test_the_creator_and_the_station_head_may_edit_only_the_creator_deletes(self):
        self.assertTrue(can_edit_case(self.creator, self.case))
        self.assertTrue(can_delete_case(self.creator, self.case))
        self.assertTrue(can_edit_case(self.head, self.case))
        self.assertFalse(can_delete_case(self.head, self.case))
        for other in (self.colleague, self.district, self.master):
            self.assertFalse(can_edit_case(other, self.case), other.role_id)
            self.assertFalse(can_delete_case(other, self.case), other.role_id)

    def test_a_station_head_edits_only_their_own_station(self):
        other_head = self._officer('other-head', 'Kalmeshwar', role='station_head')
        self.assertFalse(can_edit_case(other_head, self.case))
        # Whatever the head's rank, the role makes the head
        for rank in ('PI', 'API', 'PSI'):
            self.head.designation = rank
            self.assertTrue(can_edit_case(self.head, self.case), rank)

    def test_a_case_without_a_creator_is_read_only(self):
        self.case.created_by = ''
        self.case.save()
        self.assertFalse(can_edit_case(self.creator, self.case))
        self.assertTrue(can_edit_case(self.head, self.case))  # the head still edits it

    def test_the_creator_loses_the_right_outside_their_stations(self):
        self.case.station_name = 'Elsewhere'
        self.case.save()
        self.assertFalse(can_edit_case(self.creator, self.case))

    def test_others_cannot_edit_or_delete_through_the_api(self):
        for other in (self.colleague, self.district):
            client = self._client(other)
            response = client.put(f'/api/cases/{self.case.id}/', {'title': 'HACKED'}, format='json')
            self.assertEqual(response.status_code, 403, (other.role_id, response.content))
            response = client.delete(f'/api/cases/{self.case.id}/')
            self.assertEqual(response.status_code, 403, (other.role_id, response.content))
        self.case.refresh_from_db()
        self.assertEqual(self.case.title, 'ORIGINAL')

    def test_the_station_head_edits_but_cannot_delete_through_the_api(self):
        client = self._client(self.head)
        response = client.put(f'/api/cases/{self.case.id}/', {'title': 'BY HEAD'}, format='json')
        self.assertEqual(response.status_code, 200, response.content)
        self.case.refresh_from_db()
        self.assertEqual((self.case.title, self.case.created_by), ('BY HEAD', 'creator'))
        self.assertEqual(client.delete(f'/api/cases/{self.case.id}/').status_code, 403)

    def test_the_creator_edits_and_deletes_through_the_api(self):
        client = self._client(self.creator)
        response = client.put(f'/api/cases/{self.case.id}/', {'title': 'UPDATED'}, format='json')
        self.assertEqual(response.status_code, 200, response.content)
        self.case.refresh_from_db()
        self.assertEqual(self.case.title, 'UPDATED')
        self.assertEqual(self.case.created_by, 'creator')
        self.assertIn(client.delete(f'/api/cases/{self.case.id}/').status_code, (200, 204))
        self.assertFalse(CaseRecord.objects.filter(id=self.case.id).exists())

    def test_an_edit_cannot_change_the_creator(self):
        client = self._client(self.creator)
        client.put(f'/api/cases/{self.case.id}/', {'created_by': 'someone-else'}, format='json')
        self.case.refresh_from_db()
        self.assertEqual(self.case.created_by, 'creator')
