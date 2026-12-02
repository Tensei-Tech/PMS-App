from django.test import TestCase

from apps.cases.models import CaseRecord
from apps.core.tenancy import TenantContext
from apps.crimetab.models import (
    CaseCategory,
    CaseExtraFieldValue,
    CategoryFieldTemplate,
    FieldTemplate,
)
from apps.crimetab.services.dynamic_form_service import get_form_definition
from apps.crimetab.services.table_field_values import table_values_for_case
from apps.crimetab.views import _save_case_child_entities


class AttemptToMurderExtraFieldTests(TestCase):
    """Attempt to Murder extra fields come from the database template; answers are rows in case_extra_field_values."""

    def setUp(self):
        self.cat = CaseCategory.objects.filter(category_code='102').first() or \
            CaseCategory.objects.create(category_name='Attempt to Murder', category_code='102')
        self.tmpl = FieldTemplate.objects.filter(template_name='Attempt to Murder Extra Fields').first()
        if not self.tmpl:
            import importlib
            mig = importlib.import_module('apps.crimetab.migrations.0142_attempt_to_murder_extra_fields')
            from django.apps import apps as django_apps
            mig.forwards(django_apps, None)
            self.tmpl = FieldTemplate.objects.filter(template_name='Attempt to Murder Extra Fields').first()
        CategoryFieldTemplate.objects.get_or_create(category=self.cat, template=self.tmpl)
        # The test database keeps its data from an earlier run: bring the
        # template to today's shape (0253 no Post-Mortem & FSL, 0254 injured
        # persons list); both are idempotent
        import importlib
        from django.apps import apps as django_apps
        for name in ('0253_attempt_to_murder_no_postmortem_fsl',
                     '0254_attempt_to_murder_injured_persons_list',
                     '0255_attempt_to_murder_panchanama_ticks'):
            importlib.import_module(f'apps.crimetab.migrations.{name}').forwards(django_apps, None)

    def _case(self, cid):
        return CaseRecord.objects.create(
            id=cid, case_number=f'CR/{cid}', title='TEST ATTEMPT TO MURDER', sub_category='Attempt to Murder',
            module_key='form_1_5', station_name='TEST Station', extra_fields={}
        )

    def _payload(self):
        # 0254: the injured persons are a list (one row dict per person)
        values = {
            'atm_injured_persons': [
                {
                    'atm_same_as_complainant': 'Yes',
                    'atm_injured_name': 'Vijay Patil',
                    'atm_injured_age': '40',
                    'atm_injured_gender': 'Male',
                    'atm_injured_occupation': 'Shopkeeper',
                    'atm_injured_mobile': '9876543210',
                    'atm_injured_aadhaar': '112233445566',
                    'atm_injured_pan': 'ABCDE9999Z',
                    'atm_injured_religion': 'Hindu',
                    'atm_injured_caste': 'Maratha',
                },
                {'atm_injured_name': 'Ravi More', 'atm_injured_age': '25'},
            ],
            'atm_inquest_panchanama': 'Yes',
            'atm_inquest_datetime': '28/10/2026 11:30',
            'atm_exhumation_panchanama': 'No',
        }
        return {**values, 'extra_fields': {**values, 'keep_me': 'yes', 'extra_field_values': dict(values)}}

    def test_form_definition_has_attempt_to_murder_fields(self):
        form_def = get_form_definition(self.cat.category_id)
        field_keys = {f['field_key'] for f in form_def['fields']}
        expected_keys = [
            'atm_injured_persons',
            'atm_same_as_complainant',
            'atm_injured_name',
            'atm_injured_age',
            'atm_injured_gender',
            'atm_injured_occupation',
            'atm_injured_mobile',
            'atm_injured_aadhaar',
            'atm_injured_pan',
            'atm_injured_religion',
            'atm_injured_caste',
            'atm_inquest_panchanama',
            'atm_inquest_datetime',
            'atm_exhumation_panchanama',
            'atm_exhumation_datetime',
        ]
        for k in expected_keys:
            self.assertIn(k, field_keys, f'Missing field key: {k}')
        by_key = {f['field_key']: f for f in form_def['fields']}
        group = by_key['atm_injured_persons']
        self.assertEqual(group['field_type'], 'repeating_group')
        self.assertEqual(group['field_config']['card_columns'], 5)
        self.assertEqual(group['field_config']['header_tick']['field'], 'atm_same_as_complainant')
        self.assertEqual(group['field_config']['header_tick']['copy']['atm_injured_name'],
                         'complainant_name')
        for k in ['atm_same_as_complainant', 'atm_injured_name', 'atm_injured_caste']:
            self.assertEqual(by_key[k]['parent_field_key'], 'atm_injured_persons', k)
        # 0255: the panchanamas are ticks; their date & time opens on the tick
        for tick, dt in [('atm_inquest_panchanama', 'atm_inquest_datetime'),
                         ('atm_exhumation_panchanama', 'atm_exhumation_datetime')]:
            self.assertEqual(by_key[tick]['field_type'], 'checkbox')
            self.assertEqual(by_key[dt]['depends_on_field_key'], tick)
            self.assertFalse(by_key[dt].get('depends_on_value'))

    def test_postmortem_fsl_fields_deleted(self):
        """0253: the Post-Mortem & FSL fields and their answers are deleted."""
        import importlib
        from django.apps import apps as django_apps
        mig = importlib.import_module(
            'apps.crimetab.migrations.0253_attempt_to_murder_no_postmortem_fsl')
        with TenantContext('maharashtra'):
            mig.backwards(django_apps, None)  # the fields, as before 0253
            payload = self._payload()
            pm = {'atm_postmortem': 'Yes', 'atm_postmortem_date': '28/10/2026',
                  'atm_fsl_report': 'Yes', 'atm_fsl_report_date': '05/11/2026'}
            payload.update(pm)
            payload['extra_fields'].update(pm)
            payload['extra_fields']['extra_field_values'].update(pm)
            case = self._case('ATM_TEST_PM')
            case.extra_fields = payload['extra_fields']
            case.save()
            _save_case_child_entities(case, payload)
            saved = CaseExtraFieldValue.objects.filter(case=case, field_def__field_key__in=mig.KEYS)
            self.assertTrue(saved.exists())

            mig.forwards(django_apps, None)

            self.assertFalse(CaseExtraFieldValue.objects.filter(
                case=case, field_def__field_key__in=mig.KEYS).exists())
            # The other answers stay
            self.assertTrue(CaseExtraFieldValue.objects.filter(
                case=case, field_def__field_key='atm_injured_name').exists())
        from apps.crimetab.models import FieldTemplateField
        self.assertFalse(FieldTemplateField.objects.filter(
            template=self.tmpl, field_key__in=mig.KEYS).exists())
        form_def = get_form_definition(self.cat.category_id)
        field_keys = {f['field_key'] for f in form_def['fields']}
        for k in mig.KEYS:
            self.assertNotIn(k, field_keys, f'Still in the form: {k}')
        self.assertFalse(any((f.get('section') or '') == 'Post-Mortem & FSL'
                             for f in form_def['fields']))

    def test_values_saved_as_table_rows_and_loaded_back(self):
        with TenantContext('maharashtra'):
            payload = self._payload()
            case = self._case('ATM_TEST_1')
            case.extra_fields = payload['extra_fields']
            case.save()
            _save_case_child_entities(case, payload)

            saved = CaseExtraFieldValue.objects.filter(case=case).select_related('field_def')
            # First injured person and the single fields: row 0
            rows = {v.field_def.field_key: v.field_value for v in saved if v.row_no == 0}
            second = {v.field_def.field_key: v.field_value for v in saved if v.row_no == 1}
            self.assertEqual(second, {'atm_injured_name': 'Ravi More', 'atm_injured_age': '25'})
            self.assertEqual(rows.get('atm_same_as_complainant'), 'Yes')
            self.assertEqual(rows.get('atm_injured_name'), 'Vijay Patil')
            self.assertEqual(rows.get('atm_injured_age'), '40')
            self.assertEqual(rows.get('atm_injured_gender'), 'Male')
            self.assertEqual(rows.get('atm_injured_occupation'), 'Shopkeeper')
            self.assertEqual(rows.get('atm_injured_mobile'), '9876543210')
            self.assertEqual(rows.get('atm_injured_aadhaar'), '112233445566')
            self.assertEqual(rows.get('atm_injured_pan'), 'ABCDE9999Z')
            self.assertEqual(rows.get('atm_injured_religion'), 'Hindu')
            self.assertEqual(rows.get('atm_injured_caste'), 'Maratha')
            self.assertEqual(rows.get('atm_inquest_panchanama'), 'Yes')
            self.assertEqual(rows.get('atm_inquest_datetime'), '28/10/2026 11:30')
            self.assertEqual(rows.get('atm_exhumation_panchanama'), 'No')

            # Cleared from JSON
            case.refresh_from_db()
            self.assertEqual(case.extra_fields.get('keep_me'), 'yes')
            self.assertFalse({k for k in case.extra_fields if k.startswith('atm_')})

            # Loaded back via table_values_for_case
            loaded = table_values_for_case(case)
            persons = loaded.get('atm_injured_persons')
            self.assertEqual(len(persons), 2)
            self.assertEqual(persons[0]['atm_injured_name'], 'Vijay Patil')
            self.assertEqual(persons[0]['atm_same_as_complainant'], 'Yes')
            self.assertEqual(persons[1]['atm_injured_name'], 'Ravi More')
            self.assertEqual(persons[1]['atm_injured_age'], '25')
            self.assertEqual(loaded.get('atm_inquest_datetime'), '28/10/2026 11:30')
            self.assertEqual(loaded.get('atm_exhumation_panchanama'), 'No')
