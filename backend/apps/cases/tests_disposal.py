from rest_framework.test import APITestCase
from apps.cases.models import CaseRecord
from apps.cases.utils import get_cases_by_status
from django.urls import reverse


def seed_ad_disposal_rule():
    """The A.D. disposal settings migration 0130 adds (tests run without migrations)."""
    import importlib
    from django.apps import apps as django_apps
    from django.core.cache import cache
    importlib.import_module('apps.crimetab.migrations.0130_ad_disposal_rule_settings').forwards(django_apps, None)
    cache.clear()

class DisposalInverseLogicTests(APITestCase):
    def setUp(self):
        # Pending cases
        self.p1 = CaseRecord.objects.create(case_number='CR001', extra_fields={}, station_name='Central')
        self.p2 = CaseRecord.objects.create(case_number='CR002', extra_fields={'ccStNumber': None}, station_name='Central')
        self.p3 = CaseRecord.objects.create(case_number='CR003', extra_fields={'chargeSheetNumber': ''}, station_name='Central')
        self.p4 = CaseRecord.objects.create(case_number='CR004', extra_fields={'aFinalNo': '   '}, station_name='Central')
        self.p5 = CaseRecord.objects.create(case_number='CR005', extra_fields={'stay_by_high_court_date': '2023-01-01', 'quashed_by_high_court_date': '2023-01-02'}, station_name='Central')

        # Disposal cases
        self.d1 = CaseRecord.objects.create(case_number='CR006', extra_fields={'ccStNumber': 'CC1234'}, station_name='Central')
        self.d2 = CaseRecord.objects.create(case_number='CR007', extra_fields={'chargeSheetNumber': 'CS123'}, station_name='Central')
        self.d3 = CaseRecord.objects.create(case_number='CR008', extra_fields={'aFinalNo': 'A1'}, station_name='Central')
        self.d4 = CaseRecord.objects.create(case_number='CR009', extra_fields={'bFinalNo': 'B1'}, station_name='Central')
        self.d5 = CaseRecord.objects.create(case_number='CR010', extra_fields={'cFinalNo': 'C1'}, station_name='Central')
        self.d6 = CaseRecord.objects.create(case_number='CR011', extra_fields={'ncFinalNo': 'NC1'}, station_name='Central')
        self.d7 = CaseRecord.objects.create(case_number='CR012', extra_fields={'abatedSummaryNo': 'AS1'}, station_name='Central')

        # Multiple keys
        self.d8 = CaseRecord.objects.create(case_number='CR013', extra_fields={'ccStNumber': 'CC1234', 'chargeSheetNumber': 'CS123'}, station_name='Central')

        # With spaces (disposal because stripped value is non-empty)
        self.d9 = CaseRecord.objects.create(case_number='CR014', extra_fields={'chargeSheetNumber': '  CS999  '}, station_name='Central')

        # Track the 14 IDs created in this test
        self.created_ids = {
            self.p1.id, self.p2.id, self.p3.id, self.p4.id, self.p5.id,
            self.d1.id, self.d2.id, self.d3.id, self.d4.id, self.d5.id,
            self.d6.id, self.d7.id, self.d8.id, self.d9.id,
        }

    def test_pending_and_disposal_inverses(self):
        # Filter to only the 14 cases created in this test (DB may have pre-existing data locally)
        pending_ids = set(get_cases_by_status('pending').filter(id__in=self.created_ids).values_list('id', flat=True))
        disposal_ids = set(get_cases_by_status('disposal').filter(id__in=self.created_ids).values_list('id', flat=True))

        self.assertEqual(len(self.created_ids), 14)
        self.assertEqual(len(pending_ids) + len(disposal_ids), 14)
        self.assertEqual(len(pending_ids.intersection(disposal_ids)), 0)
        self.assertEqual(len(pending_ids), 5)
        self.assertEqual(len(disposal_ids), 9)

    def test_nc_disposal_with_preventive_action(self):
        nc_disp = CaseRecord.objects.create(
            case_number='NC001',
            module_key='nc',
            station_name='Central',
            extra_fields={
                'preventiveNumber': 'IST/101/2026',
                'outwardNumber': 'OUT/55',
                'preventiveDate': '2026-05-10',
                'preventiveCharges': {'c1': {'act': 'BNS', 'sections': ['107']}},
            }
        )
        self.assertEqual(nc_disp.status, 'Disposal')

    def test_nc_disposal_with_family_matter_reason(self):
        nc_family = CaseRecord.objects.create(
            case_number='NC002',
            module_key='nc',
            station_name='Central',
            extra_fields={
                'preventiveActionDone': 'no',
                'noPreventiveReason': 'Family matter',
            }
        )
        self.assertEqual(nc_family.status, 'Disposal')

    def test_nc_disposal_with_other_reason(self):
        nc_other = CaseRecord.objects.create(
            case_number='NC003',
            module_key='nc',
            station_name='Central',
            extra_fields={
                'preventiveActionDone': 'no',
                'noPreventiveReason': 'Other',
                'noPreventiveOtherDetails': 'Compromise between neighbours',
            }
        )
        self.assertEqual(nc_other.status, 'Disposal')

    def test_nc_pending_without_action_or_reason(self):
        nc_pending = CaseRecord.objects.create(
            case_number='NC004',
            module_key='nc',
            station_name='Central',
            extra_fields={
                'preventiveActionDone': 'yes',
                # Incomplete: missing preventive number, outward, charges
            }
        )
        self.assertEqual(nc_pending.status, 'Pending')

from django.contrib.auth import get_user_model
from unittest.mock import patch
User = get_user_model()

class DisposalAPITests(APITestCase):
    def setUp(self):
        self.user = User.objects.create_user(username='test_officer', password='pw')
        self.user.station_name = 'Central'
        self.user.state_code = 'MH'  # case views need the officer's state (tenant)
        self.user.save()
        
        self.client.force_authenticate(user=self.user)
        
        # Patch check_dynamic_permission to only allow case:view, so district/state skips work
        def mock_check_perm(user, perm_code):
            return perm_code in ['case:view']
            
        self.patcher1 = patch('apps.cases.views.check_dynamic_permission', side_effect=mock_check_perm)
        self.patcher2 = patch('apps.core.permissions.check_dynamic_permission', side_effect=mock_check_perm)
        self.patcher1.start()
        self.patcher2.start()

        # Create disposal cases for 'Central' and 'North'
        for i in range(15):
            CaseRecord.objects.create(
                case_number=f'CR_{i}',
                station_name='Central',
                extra_fields={'ccStNumber': f'CC{i}', 'disposal_date': '2023-10-01'},
                assigned_officer='Test IO'
            )
        # Out of scope case
        CaseRecord.objects.create(
            case_number='CR_NORTH',
            station_name='North',
            extra_fields={'ccStNumber': 'CC999', 'disposal_date': '2023-10-01'},
            assigned_officer='Other IO'
        )

    def tearDown(self):
        self.patcher1.stop()
        self.patcher2.stop()

    def test_scoping_and_pagination_cap(self):
        url = reverse('disposal-case-wise')
        response = self.client.get(url, {'page_size': 200})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        
        self.assertEqual(data['count'], 15)
        self.assertEqual(len(data['results']), 15)
        
    def test_time_wise_view(self):
        url = reverse('disposal-time-wise')
        response = self.client.get(url)
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(len(data), 1)
        self.assertEqual(data[0]['count'], 15)
        
    def test_designation_wise_view(self):
        url = reverse('disposal-designation-wise')
        response = self.client.get(url)
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(len(data), 1)
        self.assertEqual(data[0]['disposal_count'], 15)
        self.assertEqual(data[0]['io_uid'], '')

    def test_disposal_date_persistence(self):
        # 1. Create sets the date
        from django.utils import timezone
        import datetime
        from unittest.mock import patch

        with patch('django.utils.timezone.now', return_value=datetime.datetime(2023, 1, 1, tzinfo=datetime.timezone.utc)):
            c1 = CaseRecord.objects.create(case_number='CR_DATE_1', extra_fields={'ccStNumber': '123'}, station_name='Central')
            c1.refresh_from_db()
            self.assertEqual(c1.extra_fields['disposal_date'], '2023-01-01')

        # 2. Later update keeps the same date (freeze time to prove it)
        with patch('django.utils.timezone.now', return_value=datetime.datetime(2025, 5, 5, tzinfo=datetime.timezone.utc)):
            c1.extra_fields['chargeSheetNumber'] = '456'
            c1.save()
            c1.refresh_from_db()
            self.assertEqual(c1.extra_fields['disposal_date'], '2023-01-01') # Unchanged

        # 3. Partial update that omits extra_fields does not lose it
        with patch('django.utils.timezone.now', return_value=datetime.datetime(2026, 6, 6, tzinfo=datetime.timezone.utc)):
            c1.title = 'Updated Title'
            c1.save(update_fields=['title']) # Does not touch extra_fields
            c1.refresh_from_db()
            self.assertEqual(c1.extra_fields['disposal_date'], '2023-01-01')

        # 4. Update that clears the fields keeps the date (but it's Pending now)
        with patch('django.utils.timezone.now', return_value=datetime.datetime(2027, 7, 7, tzinfo=datetime.timezone.utc)):
            c1.extra_fields = {'ccStNumber': '', 'chargeSheetNumber': None}
            c1.save()
            c1.refresh_from_db()
            self.assertEqual(c1.extra_fields['disposal_date'], '2023-01-01') # Still kept!
            
            # Verify it is Pending
            from apps.cases.utils import get_cases_by_status
            self.assertIn(c1, get_cases_by_status('pending'))
            self.assertNotIn(c1, get_cases_by_status('disposal'))

    def test_io_filter_uid(self):
        # Two officers
        c1 = CaseRecord.objects.create(
            case_number='CR_IO_1',
            station_name='Central',
            assigned_officer_uid='io-uid-1',
            extra_fields={'ccStNumber': '111', 'disposal_date': '2023-11-01'}
        )
        c2 = CaseRecord.objects.create(
            case_number='CR_IO_2',
            station_name='Central',
            assigned_officer_uid='io-uid-2',
            extra_fields={'ccStNumber': '222', 'disposal_date': '2023-11-01'}
        )
        
        url = reverse('disposal-case-wise')
        response = self.client.get(url, {'io_uid': 'io-uid-1', 'page_size': 200})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        
        self.assertEqual(data['count'], 1)
        self.assertEqual(data['results'][0]['case_number'], 'CR_IO_1')

class ADCaseDisposalTests(APITestCase):
    def setUp(self):
        seed_ad_disposal_rule()

    def test_rule_follows_module_settings(self):
        from apps.cases.models import is_ad_case_disposed
        from apps.crimetab.models import ModuleSetting
        from django.core.cache import cache
        case = {'module_key': 'ad', 'extra_fields': {'TEST_done': 'Closed', 'TEST_done_on': '01/01/2026',
                                                     'ad_sdm_granted': 'Yes', 'ad_sdm_granted_date': '01/01/2026'}}
        self.assertTrue(is_ad_case_disposed(case))
        for key, value in (('disposal_field_key', 'TEST_done'), ('disposal_value', 'Closed'),
                           ('disposal_date_field_key', 'TEST_done_on')):
            ModuleSetting.objects.filter(module_key='ad', setting_key=key).update(setting_value=value)
        cache.clear()
        self.assertTrue(is_ad_case_disposed(case))
        case['extra_fields']['TEST_done'] = 'Open'
        self.assertFalse(is_ad_case_disposed(case))
        ModuleSetting.objects.filter(module_key='ad').delete()
        cache.clear()
        self.assertFalse(is_ad_case_disposed(case))  # no rule configured: never disposed

    def test_ad_rule(self):
        from apps.cases.utils import get_cases_by_status
        from django.utils import timezone
        from django.db import transaction
        
        with transaction.atomic():
            # 1. AD case with 7 fields (CC) should be pending as CC does not transition AD cases
            c1 = CaseRecord.objects.create(module_key='ad', extra_fields={'ccStNumber': 'AD-CC'})
            self.assertTrue(get_cases_by_status('pending').filter(id=c1.id).exists())
            
            # 2. AD case with SDM Granted = Yes AND its date is disposed
            c2 = CaseRecord.objects.create(module_key='ad', extra_fields={'ad_sdm_granted': 'Yes', 'ad_sdm_granted_date': '2023-01-01'})
            self.assertTrue(get_cases_by_status('disposal').filter(id=c2.id).exists())
            
            # 3. AD case with SDM Granted = Yes but no date is pending
            c3 = CaseRecord.objects.create(module_key='ad', extra_fields={'ad_sdm_granted': 'Yes'})
            self.assertTrue(get_cases_by_status('pending').filter(id=c3.id).exists())
            
            # 4. AD case with ONLY the SDM Granted date is pending
            c4 = CaseRecord.objects.create(module_key='ad', extra_fields={'ad_sdm_granted_date': '2023-01-01'})
            self.assertTrue(get_cases_by_status('pending').filter(id=c4.id).exists())
            
            # 5. Non-AD case with SDM Granted fields is pending (if no 7 fields)
            c5 = CaseRecord.objects.create(module_key='theft', extra_fields={'ad_sdm_granted': 'Yes', 'ad_sdm_granted_date': '2023-01-01'})
            self.assertTrue(get_cases_by_status('pending').filter(id=c5.id).exists())
            
            # 6. AD case identified by sub_category
            c6 = CaseRecord.objects.create(module_key='missing', sub_category='accidental death', extra_fields={'ad_sdm_granted': 'Yes', 'ad_sdm_granted_date': '2023-01-01'})
            self.assertTrue(get_cases_by_status('disposal').filter(id=c6.id).exists())

            # 7. SDM Granted = No (even with a date) is pending
            c7 = CaseRecord.objects.create(module_key='ad', extra_fields={'ad_sdm_granted': 'No', 'ad_sdm_granted_date': '2023-01-01'})
            self.assertTrue(get_cases_by_status('pending').filter(id=c7.id).exists())

        # Verify save() sets disposal_date for AD rule cases
        c2.refresh_from_db()
        self.assertTrue(bool(c2.extra_fields.get('disposal_date')))
        
    def test_ad_sql_vs_python(self):
        from apps.cases.utils import get_cases_by_status
        # Compare Python is_ad_case_disposed vs SQL rule for random combinations
        cases = [
            CaseRecord.objects.create(module_key='ad', extra_fields={'ad_sdm_granted': 'Yes', 'ad_sdm_granted_date': 'D'}),
            CaseRecord.objects.create(module_key='ad', extra_fields={'ad_sdm_granted': 'Yes'}),
            CaseRecord.objects.create(module_key='missing', sub_category='ad', extra_fields={'ad_sdm_granted': 'Yes', 'ad_sdm_granted_date': 'D'}),
            CaseRecord.objects.create(module_key='theft', extra_fields={'ad_sdm_granted': 'Yes', 'ad_sdm_granted_date': 'D', 'ccStNumber': '1'}),
        ]
        
        from apps.cases.models import is_ad_case_disposed
        sql_disposed_ids = set(get_cases_by_status('disposal').values_list('id', flat=True))
        
        for c in cases:
            c.refresh_from_db() # Get updated status
            python_result = is_ad_case_disposed(c) or any(bool(str(c.extra_fields.get(k, '')).strip()) for k in ['ccStNumber'])
            sql_result = c.id in sql_disposed_ids
            self.assertEqual(python_result, sql_result)
        
    def test_inverse(self):
        from apps.cases.utils import get_cases_by_status
        # Ensure pending + disposal = total, and no intersection
        CaseRecord.objects.create(module_key='ad', extra_fields={'ad_sdm_granted': 'Yes', 'ad_sdm_granted_date': 'D'})
        CaseRecord.objects.create(module_key='ad', extra_fields={'ad_sdm_granted': 'Yes'})
        
        all_ids = set(CaseRecord.objects.values_list('id', flat=True))
        disp_ids = set(get_cases_by_status('disposal').values_list('id', flat=True))
        pend_ids = set(get_cases_by_status('pending').values_list('id', flat=True))
        
        self.assertEqual(disp_ids.intersection(pend_ids), set())
        self.assertEqual(disp_ids.union(pend_ids), all_ids)

    def test_pagination_stability(self):
        from rest_framework.test import APIClient
        from django.contrib.auth import get_user_model
        from apps.core import tenancy as _tenancy_module
        User = get_user_model()
        user = User.objects.create(username='testpagi', password='123')
        user.station_name = 'Central'
        user.state_code = 'MH'  # case views need the officer's state (tenant)
        user.save()
        client = APIClient()
        client.force_authenticate(user=user)

        # Clear any stale tenant schema stack left by previous tests
        _tenancy_module._thread_local.__dict__.clear()

        CaseRecord.objects.all().delete()

        # Create 25 disposal cases with identical timestamps
        from datetime import datetime, timezone
        identical_time = datetime(2023, 1, 1, 12, 0, 0, tzinfo=timezone.utc)

        for i in range(25):
            c = CaseRecord.objects.create(
                module_key='theft',
                case_number=f'CR_{i}',
                station_name='Central',
                extra_fields={'ccStNumber': f'CC-{i}', 'disposal_date': '2023-01-01'}
            )
            CaseRecord.objects.filter(id=c.id).update(created_at=identical_time)

        from unittest.mock import patch

        with patch('apps.cases.views.check_dynamic_permission', return_value=True), \
             patch('apps.core.permissions.check_dynamic_permission', return_value=True), \
             patch('apps.core.tenancy.get_active_tenant_schema', return_value='public'), \
             patch('apps.core.tenancy.set_tenant_schema'):
            res1 = client.get('/api/cases/disposal/case-wise/?page=1&page_size=20')
            res2 = client.get('/api/cases/disposal/case-wise/?page=2&page_size=20')

        self.assertEqual(res1.status_code, 200, res1.data)
        self.assertEqual(res2.status_code, 200, res2.data)

        ids1 = [item['id'] for item in res1.data['results']]
        ids2 = [item['id'] for item in res2.data['results']]

        self.assertEqual(len(ids1), 20)
        self.assertEqual(len(ids2), 5)
        self.assertEqual(set(ids1).intersection(set(ids2)), set())

    def test_disposal_remind_io(self):
        from rest_framework.test import APIClient
        from django.contrib.auth import get_user_model
        from apps.users.models import NotificationRecord
        from unittest.mock import patch

        User = get_user_model()
        client = APIClient()
        user = User.objects.create_user(
            username='remind_supervisor',
            password='pass',
            is_staff=True
        )
        user.station_name = 'Central'
        user.state_code = 'MH'
        user.save()
        client.force_authenticate(user=user)

        case = CaseRecord.objects.create(
            case_number='CR_DISP_REMIND',
            station_name='Central',
            assigned_officer='PSI Kadam',
            assigned_officer_uid='io_uid_123',
            extra_fields={'aFinalNo': 'A-101', 'disposal_date': '2023-01-01'}
        )

        with patch('apps.cases.views.check_dynamic_permission', return_value=True), \
             patch('apps.core.permissions.check_dynamic_permission', return_value=True), \
             patch('apps.core.tenancy.get_active_tenant_schema', return_value='public'), \
             patch('apps.core.tenancy.set_tenant_schema'):
            res = client.post(f'/api/cases/disposal/{case.id}/remind/')

        self.assertEqual(res.status_code, 200, res.data)
        self.assertEqual(res.data['status'], 'success')
        self.assertIn('PSI Kadam', res.data['message'])

        notif = NotificationRecord.objects.filter(category='reminder', registration_uid='CR_DISP_REMIND').first()
        self.assertIsNotNone(notif)
        self.assertEqual(notif.target_user_uid, 'io_uid_123')
        self.assertIn('CC/ST No. Pending', notif.title)



class CaseReminderInboxTests(APITestCase):
    """Case reminders stay 7 days, or until the action they ask for is done."""

    def _remind(self, case_number, title, days_ago=0, is_read=True):
        import datetime as dt
        from django.utils import timezone
        from apps.users.models import NotificationRecord
        n = NotificationRecord.objects.create(
            target_user_uid='io_7d', target_station_name='Central', title=title, body='b',
            category='reminder', registration_uid=case_number, status='pending', is_read=is_read)
        NotificationRecord.objects.filter(pk=n.pk).update(
            created_at=timezone.now() - dt.timedelta(days=days_ago))
        return n

    def test_reminder_kept_seven_days_until_action_taken(self):
        from apps.cases.views import _active_case_reminders
        case = CaseRecord.objects.create(case_number='CR_7D', station_name='Central', extra_fields={})
        seen = self._remind('CR_7D', 'Action Required: CC/ST No. Pending for Case CR_7D', days_ago=2)
        old = self._remind('CR_7D', 'Action Required: CC/ST No. Pending for Case CR_7D', days_ago=8)

        active = dict((n.id, d) for n, d, _ in _active_case_reminders('io_7d'))
        self.assertIn(seen.id, active)          # read, but still within 7 days
        self.assertEqual(active[seen.id], 5)
        self.assertNotIn(old.id, active)        # older than 7 days

        case.extra_fields = {'cc_st_number': 'CC/123/2026'}
        case.save()
        self.assertEqual(_active_case_reminders('io_7d'), [])  # action taken

    def test_nafis_reminder_cleared_when_nafis_done(self):
        from apps.cases.views import _active_case_reminders
        case = CaseRecord.objects.create(case_number='CR_7E', station_name='Central',
                                         extra_fields={'cc_st_number': 'CC1'})
        n = self._remind('CR_7E', 'Action Required: NAFIS Pending for CR_7E', days_ago=1)
        self.assertEqual([r.id for r, _, _ in _active_case_reminders('io_7d')], [n.id])

        case.extra_fields = {'fingerprintVal': 'yes', 'fingerprintDate': '01/12/2026',
                             'nafisFingerprint': 'yes', 'nafisDate': '01/12/2026'}
        case.save()
        self.assertEqual(_active_case_reminders('io_7d'), [])

    def test_manual_reminder_only_expires(self):
        from apps.cases.views import _active_case_reminders
        CaseRecord.objects.create(case_number='CR_7F', station_name='Central',
                                  extra_fields={'cc_st_number': 'CC1'})
        n = self._remind('CR_7F', 'Charge Sheet Due: Case CR_7F', days_ago=6)
        self.assertEqual([(r.id, d) for r, d, _ in _active_case_reminders('io_7d')], [(n.id, 1)])


class StationParamFilterTests(APITestCase):
    """?station_name= from the app: a station, a district, or 'ALL'."""

    def test_station_district_and_all(self):
        from apps.crimetab.case_access import filter_by_station_param as _filter_by_station_param
        from apps.stations.models import District, PoliceStation
        d = District.objects.create(district_id='D_SP', name='SP District')
        PoliceStation.objects.create(station_id='SP_A', station_name='SP Station A', district=d, district_name='SP District')
        PoliceStation.objects.create(station_id='SP_E', station_name='SP Station Empty', district=d, district_name='SP District')
        a = CaseRecord.objects.create(case_number='SP1', station_name='SP Station A', extra_fields={})
        hq = CaseRecord.objects.create(case_number='SP2', station_name='SP HQ', extra_fields={})
        base = CaseRecord.objects.filter(id__in=[a.id, hq.id])
        ids = lambda st: {str(i) for i in _filter_by_station_param(base, st).values_list('id', flat=True)}
        a_id, hq_id = str(a.id), str(hq.id)

        self.assertEqual(ids('SP Station A'), {a_id})
        self.assertEqual(ids('sp hq'), {hq_id})              # station known only from cases
        self.assertEqual(ids('SP Station Empty'), set())     # real station, no cases
        self.assertEqual(ids('SP District'), {a_id})         # district -> its stations
        self.assertEqual(ids('ALL'), {a_id, hq_id})
        self.assertEqual(ids('Somewhere HQ'), {a_id, hq_id})  # not a station or district
