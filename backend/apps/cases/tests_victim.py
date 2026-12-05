import uuid
from unittest.mock import patch
from django.test import TestCase
from rest_framework.test import APIClient
from rest_framework import status
from django.urls import reverse
from apps.cases.models import CaseRecord
from apps.cases.utils import get_victim_cases
from django.contrib.auth import get_user_model

User = get_user_model()

class VictimCasesTests(TestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            username='victim_admin',
            password='password123',
            email='admin@example.com'
        )
        
        from apps.public_master.models import Role, Permission, RolePermission
        self.role, _ = Role.objects.get_or_create(id='officer', defaults={'name': 'Police Officer', 'level': 'station'})
        self.perm_view, _ = Permission.objects.get_or_create(id='case:view', defaults={'module': 'cases'})
        RolePermission.objects.get_or_create(role=self.role, permission=self.perm_view, defaults={'is_granted': True})
        # These cases have no police station: only a state-wide viewer sees
        # them (an officer sees only their own station's cases).
        perm_state, _ = Permission.objects.get_or_create(id='state:view_all', defaults={'module': 'state'})
        RolePermission.objects.get_or_create(role=self.role, permission=perm_state, defaults={'is_granted': True})

        self.user.role = self.role
        self.user.save()

        self.client = APIClient()
        self.client.force_authenticate(user=self.user)
        
        # Valid victim categories
        self.case1 = CaseRecord.objects.create(title='Case 1', module_key='pocso', status='Pending')
        self.case2 = CaseRecord.objects.create(title='Case 2', module_key='missing', status='Detected')
        self.case3 = CaseRecord.objects.create(title='Case 3', module_key='cheating', status='Disposal')
        
        # Invalid categories (should not be in victim list)
        self.case4 = CaseRecord.objects.create(title='Case 4', module_key='theft', status='Pending')
        self.case5 = CaseRecord.objects.create(title='Case 5', module_key='murder', status='Disposal')

    def test_get_victim_cases_utility(self):
        """Utility should only return cases in the victim target modules."""
        qs = get_victim_cases()
        ids = [str(id) for id in list(qs.values_list('id', flat=True))]
        
        self.assertIn(str(self.case1.id), ids)
        self.assertIn(str(self.case2.id), ids)
        self.assertIn(str(self.case3.id), ids)
        self.assertNotIn(str(self.case4.id), ids)
        self.assertNotIn(str(self.case5.id), ids)

    def test_victim_case_wise_api(self):
        """Victim Case Wise API should return only the valid cases."""
        url = reverse('victim-case-wise')
        response = self.client.get(url)
        
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        # Verify pagination or list structure
        data = response.json()
        results = data.get('results', data)
        
        ids = [item['id'] for item in results]
        self.assertIn(str(self.case1.id), ids)
        self.assertNotIn(str(self.case4.id), ids)

    def test_victim_stats_api(self):
        """Victim Stats API should return structured counts with women distinguishing adult females."""
        case_adult_woman = CaseRecord.objects.create(
            id=str(uuid.uuid4()),
            title='Adult Woman Case',
            module_key='crime_women',
            status='Pending',
            extra_fields={'victim_gender': 'Female', 'victim_age': 28}
        )
        case_minor_girl = CaseRecord.objects.create(
            id=str(uuid.uuid4()),
            title='Minor Girl Case',
            module_key='crime_women',
            status='Pending',
            extra_fields={'victim_gender': 'Female', 'victim_age': 7}
        )

        url = reverse('victim-stats')
        response = self.client.get(url)
        
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        data = response.json()
        
        self.assertIn('stats', data)
        self.assertIn('total_cases', data)
        stats = data['stats']
        self.assertIn('gender', stats)
        self.assertIn('age', stats)
        # Verify female counts both adult and minor females, while women counts adult females
        self.assertGreaterEqual(stats.get('female', 0), 2)
        self.assertGreaterEqual(stats.get('women', 0), 1)
        self.assertGreaterEqual(stats.get('minor_female', 0), 1)
        self.assertTrue(stats.get('female', 0) >= stats.get('women', 0))

    def test_extract_case_victims_and_filter_matching(self):
        """Test extraction of victims across commonForm, persons, and extra_fields."""
        from apps.cases.views import extract_case_victims, case_matches_victim_filter

        # Case with multiple nested victims in commonForm
        multi_victim_case = CaseRecord.objects.create(
            title='Multi Victim Case',
            module_key='crime_women',
            status='Pending',
            extra_fields={
                'commonForm': {
                    'victims': [
                        {'gender': 'Female', 'age': '24', 'pwd': False, 'condition': 'Injured'},
                        {'gender': 'Male', 'age': '4', 'pwd': True, 'mentally_vulnerable': True, 'condition': 'Normal'},
                        {'gender': 'Female', 'age': '65', 'pwd': False, 'condition': 'Deceased'}
                    ]
                }
            }
        )
        victims = extract_case_victims(multi_victim_case)
        self.assertEqual(len(victims), 3)

        # Verify filters match correctly
        self.assertTrue(case_matches_victim_filter(multi_victim_case, 'female'))
        self.assertTrue(case_matches_victim_filter(multi_victim_case, 'male'))
        self.assertTrue(case_matches_victim_filter(multi_victim_case, 'minor'))
        self.assertTrue(case_matches_victim_filter(multi_victim_case, 'below_5'))
        self.assertTrue(case_matches_victim_filter(multi_victim_case, 'senior'))
        self.assertTrue(case_matches_victim_filter(multi_victim_case, 'above_60'))
        self.assertTrue(case_matches_victim_filter(multi_victim_case, 'pwd'))
        self.assertTrue(case_matches_victim_filter(multi_victim_case, 'mentally_vulnerable'))
        self.assertTrue(case_matches_victim_filter(multi_victim_case, 'injured'))
        self.assertTrue(case_matches_victim_filter(multi_victim_case, 'deceased'))

    def test_missing_and_traced_victim_filters(self):
        """Test tracing status classification for missing/kidnapping cases."""
        from apps.cases.views import extract_case_victims, case_matches_victim_filter

        # Pending missing case
        missing_case = CaseRecord.objects.create(
            title='Missing Boy',
            module_key='missing',
            status='Pending',
            extra_fields={'victim_gender': 'Male', 'victim_age': 12}
        )
        v_missing = extract_case_victims(missing_case)
        self.assertTrue(v_missing[0]['is_missing'])
        self.assertFalse(v_missing[0]['is_traced'])
        self.assertTrue(v_missing[0]['is_pending_tracing'])
        self.assertTrue(case_matches_victim_filter(missing_case, 'missing'))
        self.assertTrue(case_matches_victim_filter(missing_case, 'pending_tracing'))
        self.assertFalse(case_matches_victim_filter(missing_case, 'traced'))

        # Traced missing case
        traced_case = CaseRecord.objects.create(
            title='Traced Girl',
            module_key='kidnapping',
            status='Detected',
            extra_fields={'victim_gender': 'Female', 'victim_age': 16}
        )
        v_traced = extract_case_victims(traced_case)
        self.assertTrue(v_traced[0]['is_missing'])
        self.assertTrue(v_traced[0]['is_traced'])
        self.assertFalse(v_traced[0]['is_pending_tracing'])
        self.assertTrue(case_matches_victim_filter(traced_case, 'missing'))
        self.assertTrue(case_matches_victim_filter(traced_case, 'traced'))
        self.assertFalse(case_matches_victim_filter(traced_case, 'pending_tracing'))

    def test_victim_time_and_io_wise_filtered_views(self):
        """Test that time-wise and IO-wise views accept victim_filter parameter."""
        # Query with female filter
        time_res = self.client.get(reverse('victim-time-wise'), {'victim_filter': 'female'})
        self.assertEqual(time_res.status_code, status.HTTP_200_OK)

        io_res = self.client.get(reverse('victim-io-wise'), {'victim_filter': 'minor'})
        self.assertEqual(io_res.status_code, status.HTTP_200_OK)

    def test_multiple_selected_victim_filters(self):
        """Test combining multiple comma-separated victim filters."""
        from apps.cases.views import case_matches_victim_filter, apply_victim_filter_queryset

        case_minor_female = CaseRecord.objects.create(
            id=str(uuid.uuid4()),
            title='Minor Female Victim',
            module_key='crime_women',
            status='Pending',
            station_name='TUMSAR',
            extra_fields={'victim_gender': 'Female', 'victim_age': 12}
        )
        case_adult_female = CaseRecord.objects.create(
            id=str(uuid.uuid4()),
            title='Adult Female Victim',
            module_key='crime_women',
            status='Pending',
            station_name='TUMSAR',
            extra_fields={'victim_gender': 'Female', 'victim_age': 25}
        )
        case_minor_male = CaseRecord.objects.create(
            id=str(uuid.uuid4()),
            title='Minor Male Victim',
            module_key='pocso',
            status='Pending',
            station_name='TUMSAR',
            extra_fields={'victim_gender': 'Male', 'victim_age': 10}
        )
        case_senior_pwd = CaseRecord.objects.create(
            id=str(uuid.uuid4()),
            title='Senior PWD Victim',
            module_key='missing',
            status='Pending',
            station_name='TUMSAR',
            extra_fields={'victim_gender': 'Female', 'victim_age': 68, 'pwd': True}
        )
        case_multi = CaseRecord.objects.create(
            id=str(uuid.uuid4()),
            title='Joint Multi-Victim Case',
            module_key='crime_women',
            status='Pending',
            station_name='TUMSAR',
            extra_fields={
                'commonForm': {
                    'victims': [
                        {'gender': 'Female', 'age': 35},
                        {'gender': 'Male', 'age': 8}
                    ]
                }
            }
        )

        # Multi-filter match across groups (e.g. Gender AND Category):
        # Case must satisfy both active groups
        self.assertTrue(case_matches_victim_filter(case_minor_female, 'female,minor'))
        self.assertTrue(case_matches_victim_filter(case_multi, 'female,minor'))
        self.assertTrue(case_matches_victim_filter(case_multi, 'female, minor'))
        self.assertFalse(case_matches_victim_filter(case_adult_female, 'female,minor'))
        self.assertFalse(case_matches_victim_filter(case_minor_male, 'female,minor'))

        # Within the same group (OR logic):
        self.assertTrue(case_matches_victim_filter(case_adult_female, 'female,male'))
        self.assertTrue(case_matches_victim_filter(case_minor_male, 'female,male'))
        self.assertTrue(case_matches_victim_filter(case_senior_pwd, 'pwd,senior'))

        # Unknown / malformed filter keys are safely ignored (aligning with frontend Set.intersection):
        self.assertTrue(case_matches_victim_filter(case_minor_female, 'female,minor,unknown_filter_token'))
        self.assertTrue(case_matches_victim_filter(case_adult_female, 'unknown_filter_token'))  # Falls back to match all

        # Queryset filtering with multi-filter
        qs = CaseRecord.objects.filter(id__in=[case_minor_female.id, case_adult_female.id, case_minor_male.id, case_senior_pwd.id])
        filtered_qs = apply_victim_filter_queryset(qs, 'female,minor')
        self.assertEqual(filtered_qs.count(), 1)
        self.assertEqual(str(filtered_qs.first().id), str(case_minor_female.id))

    def test_victim_station_filtering(self):
        """Test that station_name query parameter isolates cases by station."""
        from apps.public_master.models import Permission, RolePermission
        # State-wide viewing, so both stations are in scope and only the
        # station_name parameter separates them.
        perm_dist, _ = Permission.objects.get_or_create(id='state:view_all', defaults={'module': 'state'})
        RolePermission.objects.get_or_create(role=self.role, permission=perm_dist, defaults={'is_granted': True})

        st_case_1 = CaseRecord.objects.create(
            id=str(uuid.uuid4()),
            title='Station A Victim Case',
            module_key='crime_women',
            status='Pending',
            station_name='Station A',
            extra_fields={'victim_gender': 'Female'}
        )
        st_case_2 = CaseRecord.objects.create(
            id=str(uuid.uuid4()),
            title='Station B Victim Case',
            module_key='crime_women',
            status='Pending',
            station_name='Station B',
            extra_fields={'victim_gender': 'Female'}
        )

        # Test case-wise station filter
        url_case_wise = reverse('victim-case-wise')
        res_a = self.client.get(url_case_wise, {'station_name': 'Station A'})
        self.assertEqual(res_a.status_code, status.HTTP_200_OK)
        ids_a = [str(item['id']) for item in res_a.json().get('results', res_a.json())]
        self.assertIn(str(st_case_1.id), ids_a)
        self.assertNotIn(str(st_case_2.id), ids_a)

        # Test stats station filter
        url_stats = reverse('victim-stats')
        res_stats_a = self.client.get(url_stats, {'station_name': 'Station A'})
        self.assertEqual(res_stats_a.status_code, status.HTTP_200_OK)
        # Should count only Station A
        self.assertGreaterEqual(res_stats_a.json().get('total_cases', 0), 1)

