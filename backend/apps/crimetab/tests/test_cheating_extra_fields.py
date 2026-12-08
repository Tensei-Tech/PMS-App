from django.test import TestCase

from apps.cases.models import CaseRecord
from apps.core.tenancy import TenantContext
from apps.crimetab.models import (
    CaseCategory,
    CaseExtraFieldValue,
    CategoryFieldTemplate,
    FieldTemplate,
    FieldTemplateField,
)
from apps.crimetab.serializers import FullCaseDetailSerializer
from apps.crimetab.services.dynamic_form_service import get_form_definition
from apps.crimetab.views import _save_case_child_entities


def _cheating_template():
    """The template as migrated: built by 0137 when missing, then 0276 (Mode
    of Cheating and Nature of Fraud in place of the Cash / Online / Bank ticks)
    and 0277 (no victim count; each victim has an Address)."""
    import importlib
    from django.apps import apps as django_apps
    if not FieldTemplate.objects.filter(template_name='Cheating Extra Fields').exists():
        importlib.import_module(
            'apps.crimetab.migrations.0137_cheating_extra_fields').forwards(django_apps, None)
    importlib.import_module(
        'apps.crimetab.migrations.0276_cheating_mode_and_nature_of_fraud').forwards(django_apps, None)
    importlib.import_module(
        'apps.crimetab.migrations.0277_victim_details_open_and_address').forwards(django_apps, None)
    return FieldTemplate.objects.get(template_name='Cheating Extra Fields')


class CheatingExtraFieldTests(TestCase):
    """Cheating extra fields come from the database template; answers are rows in case_extra_field_values."""

    def setUp(self):
        self.cat = CaseCategory.objects.filter(category_code='109').first() or \
            CaseCategory.objects.create(category_name='Cheating', category_code='109')
        self.tmpl = _cheating_template()
        CategoryFieldTemplate.objects.get_or_create(category=self.cat, template=self.tmpl)

    def _case(self, cid):
        return CaseRecord.objects.create(
            id=cid, case_number=f'CR/{cid}', title='TEST', sub_category='Cheating',
            module_key='form_1_5', station_name='TEST Station', extra_fields={}
        )

    def _payload(self):
        values = {
            'cheating_mode': ['Cash', 'Online Payment (UPI)'],
            'cheating_fraud_nature': ['Investment Fraud', 'Chit fund scheme'],  # typed Other
            'cheating_total_value': '125000',
            'cheating_victims': [
                {'cheating_victim_name': 'Ramesh Kumar', 'cheating_victim_age': '35', 'cheating_victim_gender': 'Male',
                 'cheating_victim_address': 'Sadar, Nagpur'},
                {'cheating_victim_name': 'Sita Devi', 'cheating_victim_age': '28', 'cheating_victim_gender': 'Female'},
            ],
        }
        return {**values, 'extra_fields': {**values, 'keep_me': 'yes', 'extra_field_values': dict(values)}}

    def test_form_definition_has_cheating_fields(self):
        keys = {f['field_key'] for f in get_form_definition(self.cat.category_id)['fields']}
        self.assertIn('cheating_mode', keys)
        self.assertIn('cheating_fraud_nature', keys)
        self.assertIn('cheating_total_value', keys)
        self.assertNotIn('cheating_cash', keys)
        self.assertNotIn('cheating_victim_count', keys)
        self.assertIn('cheating_victims', keys)
        self.assertIn('cheating_victim_name', keys)
        self.assertIn('cheating_victim_age', keys)
        self.assertIn('cheating_victim_gender', keys)
        self.assertIn('cheating_victim_address', keys)

    def test_values_saved_as_table_rows_and_loaded_back(self):
        with TenantContext('maharashtra'):
            payload = self._payload()
            case = self._case('CHEAT_TEST_1')
            case.extra_fields = payload['extra_fields']
            case.save()
            _save_case_child_entities(case, payload)

            rows = {(v.field_def.field_key, v.row_no): v.field_value
                    for v in CaseExtraFieldValue.objects.filter(case=case).select_related('field_def')}
            self.assertEqual(rows.get(('cheating_mode', 0)), 'Cash')
            self.assertEqual(rows.get(('cheating_mode', 1)), 'Online Payment (UPI)')
            self.assertEqual(rows.get(('cheating_fraud_nature', 1)), 'Chit fund scheme')
            self.assertEqual(rows.get(('cheating_total_value', 0)), '125000')
            self.assertEqual(rows.get(('cheating_victim_name', 0)), 'Ramesh Kumar')
            self.assertEqual(rows.get(('cheating_victim_age', 0)), '35')
            self.assertEqual(rows.get(('cheating_victim_gender', 0)), 'Male')
            self.assertEqual(rows.get(('cheating_victim_address', 0)), 'Sadar, Nagpur')
            self.assertEqual(rows.get(('cheating_victim_name', 1)), 'Sita Devi')
            self.assertEqual(rows.get(('cheating_victim_age', 1)), '28')
            self.assertEqual(rows.get(('cheating_victim_gender', 1)), 'Female')

            # Cleared from JSON
            case.refresh_from_db()
            self.assertEqual(case.extra_fields.get('keep_me'), 'yes')
            self.assertFalse({k for k in case.extra_fields if k.startswith('cheating_')})

            # Loaded back in the shape the form expects
            from apps.crimetab.services.table_field_values import table_values_for_case
            extra = table_values_for_case(case)
            self.assertEqual(extra['cheating_mode'], ['Cash', 'Online Payment (UPI)'])
            self.assertEqual(extra['cheating_fraud_nature'], ['Investment Fraud', 'Chit fund scheme'])
            self.assertEqual(extra['cheating_total_value'], '125000')
            self.assertEqual(len(extra['cheating_victims']), 2)
            self.assertEqual(extra['cheating_victims'][0]['cheating_victim_name'], 'Ramesh Kumar')
            self.assertEqual(extra['cheating_victims'][0]['cheating_victim_address'], 'Sadar, Nagpur')
            self.assertEqual(extra['cheating_victims'][1]['cheating_victim_name'], 'Sita Devi')


class CoinExtraFieldTests(TestCase):
    """Coin categories (128 and STAND_COIN) share Cheating Extra Fields."""

    def setUp(self):
        self.tmpl = _cheating_template()

        self.cat_128 = CaseCategory.objects.filter(category_code='128').first() or \
            CaseCategory.objects.create(category_name='Coin', category_code='128')
        self.cat_stand = CaseCategory.objects.filter(category_code='STAND_COIN').first() or \
            CaseCategory.objects.create(category_name='Coin', category_code='STAND_COIN')

        CategoryFieldTemplate.objects.get_or_create(category=self.cat_128, template=self.tmpl)
        CategoryFieldTemplate.objects.get_or_create(category=self.cat_stand, template=self.tmpl)

    def test_form_definition_has_coin_fields(self):
        if self.cat_128:
            keys_128 = {f['field_key'] for f in get_form_definition(self.cat_128.category_id)['fields']}
            self.assertIn('cheating_mode', keys_128)
            self.assertNotIn('cheating_victim_count', keys_128)
            self.assertIn('cheating_victims', keys_128)

        if self.cat_stand:
            keys_stand = {f['field_key'] for f in get_form_definition(self.cat_stand.category_id)['fields']}
            self.assertIn('cheating_mode', keys_stand)
            self.assertNotIn('cheating_victim_count', keys_stand)
            self.assertIn('cheating_victims', keys_stand)

    def test_coin_case_values_saved_and_loaded(self):
        with TenantContext('maharashtra'):
            case = CaseRecord.objects.create(
                id='COIN_TEST_1', case_number='CR/COIN_1', title='COIN TEST', sub_category='Coin',
                module_key='form_1_5', station_name='TEST Station', extra_fields={}
            )
            payload = {
                'cheating_mode': ['Cheque'],
                'cheating_fraud_nature': ['Job / Employment Fraud'],
                'cheating_total_value': '50000',
                'cheating_victims': [
                    {'cheating_victim_name': 'Anita Roy', 'cheating_victim_age': '30', 'cheating_victim_gender': 'Female'},
                ],
            }
            payload['extra_fields'] = {**payload, 'extra_field_values': dict(payload)}
            case.extra_fields = payload['extra_fields']
            case.save()
            _save_case_child_entities(case, payload)

            from apps.crimetab.services.table_field_values import table_values_for_case
            extra = table_values_for_case(case)
            self.assertEqual(extra['cheating_mode'], ['Cheque'])
            self.assertEqual(extra['cheating_fraud_nature'], ['Job / Employment Fraud'])
            self.assertEqual(extra['cheating_total_value'], '50000')
            self.assertEqual(len(extra['cheating_victims']), 1)
            self.assertEqual(extra['cheating_victims'][0]['cheating_victim_name'], 'Anita Roy')


class ExtortionExtraFieldTests(TestCase):
    """Extortion category (114) shares Cheating Extra Fields."""

    def setUp(self):
        self.tmpl = _cheating_template()

        self.cat_114 = CaseCategory.objects.filter(category_code='114').first() or \
            CaseCategory.objects.create(category_name='Extortion', category_code='114')

        CategoryFieldTemplate.objects.get_or_create(category=self.cat_114, template=self.tmpl)

    def test_form_definition_has_extortion_fields(self):
        keys = {f['field_key'] for f in get_form_definition(self.cat_114.category_id)['fields']}
        self.assertIn('cheating_mode', keys)
        self.assertNotIn('cheating_victim_count', keys)
        self.assertIn('cheating_victims', keys)

    def test_extortion_case_values_saved_and_loaded(self):
        with TenantContext('maharashtra'):
            case = CaseRecord.objects.create(
                id='EXTORT_TEST_1', case_number='CR/EXTORT_1', title='EXTORT TEST', sub_category='Extortion',
                module_key='form_1_5', station_name='TEST Station', extra_fields={}
            )
            payload = {
                'cheating_mode': ['Cash', 'Bank Transfer (NEFT/RTGS/IMPS)'],
                'cheating_fraud_nature': ['Land / Property Fraud'],
                'cheating_total_value': '150000',
                'cheating_victims': [
                    {'cheating_victim_name': 'Vikram Singh', 'cheating_victim_age': '42', 'cheating_victim_gender': 'Male'},
                ],
            }
            payload['extra_fields'] = {**payload, 'extra_field_values': dict(payload)}
            case.extra_fields = payload['extra_fields']
            case.save()
            _save_case_child_entities(case, payload)

            from apps.crimetab.services.table_field_values import table_values_for_case
            extra = table_values_for_case(case)
            self.assertEqual(extra['cheating_mode'], ['Cash', 'Bank Transfer (NEFT/RTGS/IMPS)'])
            self.assertEqual(extra['cheating_fraud_nature'], ['Land / Property Fraud'])
            self.assertEqual(extra['cheating_total_value'], '150000')
            self.assertEqual(len(extra['cheating_victims']), 1)
            self.assertEqual(extra['cheating_victims'][0]['cheating_victim_name'], 'Vikram Singh')


