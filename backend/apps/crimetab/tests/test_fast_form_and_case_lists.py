"""Form layouts and case lists: same answers, far fewer database trips.

Each trip from Render to Supabase costs ~65 ms, so a lookup per Act, per
dropdown field or per case added seconds to opening a form or a list.
"""
import datetime

from django.core.cache import cache
from django.db import connection
from django.test import TestCase
from django.test.utils import CaptureQueriesContext
from django.utils import timezone

from apps.cases.models import CaseRecord
from apps.cases.serializers import CaseRecordSerializer
from apps.core.tenancy import TenantContext
from apps.crimetab.models import CaseCategory, CategoryFieldTemplate, FieldTemplate, FieldTemplateField
from apps.crimetab.models.common_form import Act, ActSection, ArrestReleaseStatus, CasesPerson
from apps.crimetab.models.dynamic_engine import OptionValue
from apps.crimetab.services.dynamic_form_service import (
    get_acts_and_sections,
    get_form_definition,
    get_option_values_by_group,
    get_option_values_for_groups,
)


class FastFormDefinitionTests(TestCase):

    def setUp(self):
        cache.clear()
        for n in range(5):
            act = Act.objects.create(act_name=f'Test Act {n}', display_order=n)
            for sec in ('3', '1', '2'):
                ActSection.objects.create(act=act, section_number=sec, section_title=f'Title {sec}')
        OptionValue.objects.create(option_group='speed_colour', option_value='Red', display_order=2)
        OptionValue.objects.create(option_group='speed_colour', option_value='Blue', display_order=1)
        OptionValue.objects.create(option_group='speed_colour', option_value='Old', display_order=0, is_active=False)
        OptionValue.objects.create(option_group='speed_size', option_value='Big', display_order=1)

        self.cat = CaseCategory.objects.create(category_name='Speed Test Cat', category_code='speed_test_cat')
        tmpl = FieldTemplate.objects.create(template_name='Speed Test Template')
        CategoryFieldTemplate.objects.create(category=self.cat, template=tmpl)
        for i, (key, src) in enumerate([('colour', 'speed_colour'), ('size', 'speed_size'), ('note', '')]):
            FieldTemplateField.objects.create(
                template=tmpl, field_key=key, field_label=key.title(), field_type='dropdown',
                display_order=i, options_source=src or None, field_config={})

    def test_acts_built_with_two_queries_sections_in_order(self):
        with CaptureQueriesContext(connection) as q:
            acts = get_acts_and_sections()
        self.assertLessEqual(len(q), 2)
        self.assertEqual([s['val'] for s in acts['Test Act 0']['sections']], ['1', '2', '3'])
        self.assertEqual(acts['Test Act 0']['sections'][0]['label'], '1 - Title 1')

    def test_option_groups_in_one_query_match_single_lookups(self):
        with CaptureQueriesContext(connection) as q:
            got = get_option_values_for_groups(['speed_colour', 'speed_size', 'speed_missing', ''])
        self.assertEqual(len(q), 1)
        self.assertEqual(got['speed_colour'], get_option_values_by_group('speed_colour'))
        self.assertEqual(got['speed_colour'], ['Blue', 'Red'])
        self.assertEqual(got['speed_size'], ['Big'])
        self.assertEqual(got['speed_missing'], [])

    def test_form_definition_unchanged_and_second_open_is_cheaper(self):
        with CaptureQueriesContext(connection) as first:
            d1 = get_form_definition(self.cat.category_id)
        with CaptureQueriesContext(connection) as second:
            d2 = get_form_definition(self.cat.category_id)
        self.assertEqual(d1, d2)
        fields = {f['field_key']: f for f in d1['fields']}
        self.assertEqual(fields['colour']['field_config']['options'], ['Blue', 'Red'])
        self.assertEqual(fields['size']['field_config']['options'], ['Big'])
        self.assertNotIn('options', fields['note']['field_config'])
        self.assertIn('Test Act 3', d1['acts_sections'])
        self.assertIn('POCSO', d1['acts_sections'])  # statutory fallback still added
        self.assertLess(len(second), len(first))

    def test_fallback_acts_do_not_leak_into_the_cached_list(self):
        get_form_definition(self.cat.category_id)
        get_form_definition(self.cat.category_id)
        from apps.crimetab.services import dynamic_form_service as svc
        cached = svc._cached('acts_sections', svc.get_acts_and_sections)
        self.assertNotIn('POCSO', cached)


class BatchedArrestDateTests(TestCase):

    def setUp(self):
        self.ctx = TenantContext('maharashtra')
        self.ctx.__enter__()

    def tearDown(self):
        self.ctx.__exit__(None, None, None)

    def _case(self, cid, **extra):
        return CaseRecord.objects.create(
            id=cid, case_number=f'CR/{cid}', station_name='TEST', module_key='form_1_5',
            status='Pending', extra_fields=extra)

    def _arrest(self, case, day):
        person = CasesPerson.objects.create(case=case, role='accused', name=f'P{day}')
        ArrestReleaseStatus.objects.create(person=person, arrest_datetime=timezone.make_aware(
            datetime.datetime(2026, 10, day, 10, 0)))

    def test_list_matches_one_by_one_and_uses_constant_queries(self):
        a = self._case('ARR_A')
        self._arrest(a, 7)
        self._arrest(a, 3)  # added later: the first person (lowest id) wins
        self._case('ARR_B', arrest_date='2026-01-02')
        c = self._case('ARR_C')
        CasesPerson.objects.create(case=c, role='accused', name='Not arrested')
        cases = list(CaseRecord.objects.filter(id__in=['ARR_A', 'ARR_B', 'ARR_C']).order_by('id'))

        one_by_one = [CaseRecordSerializer(x).data['arrest_date'] for x in cases]
        with CaptureQueriesContext(connection) as q:
            listed = [row['arrest_date'] for row in CaseRecordSerializer(cases, many=True).data]
        self.assertEqual(listed, one_by_one)
        self.assertTrue(listed[0].startswith('2026-10-07'))
        self.assertEqual(listed[1], '2026-01-02')
        self.assertIsNone(listed[2])
        self.assertLessEqual(len(q), 1)

        for n in range(5):
            self._arrest(self._case(f'ARR_X{n}'), 1 + n)
        more = list(CaseRecord.objects.filter(id__startswith='ARR_'))
        with CaptureQueriesContext(connection) as q2:
            CaseRecordSerializer(more, many=True).data
        self.assertLessEqual(len(q2), 1)
