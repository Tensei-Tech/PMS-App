import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.cases.models import CaseRecord
from apps.core.tenancy import TenantContext
from apps.crimetab.models import (
    CaseCategory,
    CaseExtraFieldValue,
    CategoryFieldTemplate,
    FieldTemplate,
    FieldTemplateField,
    OptionValue,
)
from apps.crimetab.services.table_field_values import table_values_for_case
from apps.crimetab.views import _save_case_child_entities

M0153 = importlib.import_module('apps.crimetab.migrations.0153_hbt_extra_fields')
MIG = importlib.import_module('apps.crimetab.migrations.0216_hbt_stolen_property_like_theft')


class HbtStolenPropertyTests(TestCase):
    """0216: HBT stolen and recovered property drawn like Theft."""

    def setUp(self):
        # A migrated database also ran 0270, which copies Robbery's Stolen
        # Property list into HBT: put HBT's fields back as they were first
        importlib.import_module(
            'apps.crimetab.migrations.0270_theft_hbt_stolen_like_robbery').backwards(django_apps, None)
        if not FieldTemplate.objects.filter(template_name=MIG.TEMPLATE).exists():
            M0153.forwards(django_apps, None)
        MIG.forwards(django_apps, None)
        # A migrated database already ran the later recovery changes (Other
        # (type) 0222, Total / Partial instead of Recovered Value 0224,
        # Recovered Details 0225): undo them, newest first, so 0216 is
        # checked on its own
        for name in ('0225_stolen_property_recovery_note', '0224_stolen_property_recovery_extent',
                     '0222_stolen_property_returned_other'):
            importlib.import_module(f'apps.crimetab.migrations.{name}').backwards(django_apps, None)

    def _fields(self):
        return {f.field_key: f
                for f in FieldTemplateField.objects.filter(template__template_name=MIG.TEMPLATE)}

    def test_list_is_shown_by_type_with_recovery(self):
        cfg = self._fields()[MIG.LIST].field_config
        self.assertEqual(cfg['layout'], 'by_type')
        self.assertEqual(cfg['type_field'], 'hbt_theft_types')
        self.assertEqual(cfg['recovery_section'], 'Recovered Property')
        self.assertEqual(cfg['recovered_field'], 'hbt_recovered')
        self.assertEqual(cfg['name_field'], 'hbt_stolen_name')

    def test_line_fields_in_order(self):
        f = self._fields()
        line = sorted((x for x in f.values() if x.parent_field_key == MIG.LIST),
                      key=lambda x: x.display_order)
        self.assertEqual([x.field_label for x in line], [
            'Type of Property', 'Name of Property', 'Description / Markings', 'Value (₹)',
            'Recovered', 'Recovery Date', 'Recovered From', 'Recovered Value (₹)',
            'Returned to Owner'])
        for x in line:
            self.assertEqual(x.section, MIG.SECTION, x.field_key)
            self.assertFalse(x.is_required, x.field_key)
        t = f['hbt_theft_types']
        self.assertEqual((t.field_type, t.options_source),
                         ('dropdown', '/api/options/hbt_theft_types/'))
        self.assertTrue(f['hbt_stolen_value'].field_config.get('sum_value'))
        self.assertTrue(f['hbt_recovered_value'].field_config.get('recovery_value'))
        self.assertFalse(f['hbt_recovered_value'].field_config.get('sum_value'))
        self.assertEqual(f['hbt_recovered_return_to_owner'].field_type, 'checkbox')
        for key in ('hbt_recovered', 'hbt_recovered_datetime', 'hbt_recovered_from',
                    'hbt_recovered_value', 'hbt_recovered_return_to_owner'):
            self.assertEqual(f[key].field_config.get('part'), 'recovery', key)

    def test_old_tabs_and_fields_removed(self):
        f = self._fields()
        self.assertFalse(set(MIG.REMOVED) & set(f))
        sections = {x.section for x in f.values()}
        self.assertEqual(sections, {MIG.SECTION})   # no Type of Theft / Recovered tab

    def test_items_and_recovery_saved_per_row(self):
        cat = CaseCategory.objects.filter(category_name__iexact='HBT').first() or \
            CaseCategory.objects.create(category_name='HBT', category_code='TEST_HBT_BT')
        CategoryFieldTemplate.objects.get_or_create(
            category=cat, template=FieldTemplate.objects.get(template_name=MIG.TEMPLATE))
        values = {MIG.LIST: [
            {'hbt_theft_types': 'Cash', 'hbt_stolen_name': 'Cash', 'hbt_stolen_value': '5000'},
            {'hbt_theft_types': 'Precious Metal / Jewellery', 'hbt_stolen_name': 'Gold chain',
             'hbt_stolen_value': '60000', 'hbt_recovered': True,
             'hbt_recovered_datetime': '20/11/2026', 'hbt_recovered_from': 'Accused',
             'hbt_recovered_value': '60000', 'hbt_recovered_return_to_owner': True},
        ]}
        with TenantContext('maharashtra'):
            case = CaseRecord.objects.create(
                id='HBT_BT_1', case_number='CR/HBT_BT_1', title='TEST', sub_category='HBT',
                module_key='form_1_5', station_name='TEST Station', extra_fields=dict(values))
            _save_case_child_entities(case, {**values, 'extra_fields': dict(values)})
            rows = {(v.field_def.field_key, v.row_no): v.field_value
                    for v in CaseExtraFieldValue.objects.filter(case=case).select_related('field_def')}
            self.assertEqual(rows[('hbt_theft_types', 1)], 'Precious Metal / Jewellery')
            self.assertEqual(rows[('hbt_recovered_from', 1)], 'Accused')
            loaded = table_values_for_case(case)[MIG.LIST]
            self.assertEqual([r['hbt_theft_types'] for r in loaded],
                             ['Cash', 'Precious Metal / Jewellery'])
            self.assertNotIn('hbt_recovered', loaded[0])
            self.assertEqual(loaded[1]['hbt_recovered'], 'Yes')
            self.assertEqual(loaded[1]['hbt_recovered_return_to_owner'], 'Yes')

    def test_types_are_real_options(self):
        self.assertTrue(OptionValue.objects.filter(option_group='hbt_theft_types').exists())

    def test_backwards_and_forwards_again(self):
        MIG.backwards(django_apps, None)
        f = self._fields()
        self.assertEqual((f['hbt_theft_types'].field_type, f['hbt_theft_types'].section),
                         ('multi_select', 'Type of Theft'))
        self.assertIn('hbt_recovered_props', f)
        self.assertIn('hbt_stolen_total_value', f)
        self.assertNotIn('hbt_recovered', f)
        self.assertEqual(f['hbt_recovered_from'].parent_field_key, 'hbt_recovered_props')
        self.assertEqual(f['hbt_recovered_datetime'].field_type, 'datetime')
        self.assertTrue(f['hbt_stolen_name'].is_required)
        self.assertNotIn('layout', f[MIG.LIST].field_config or {})
        self.assertNotIn('part', f['hbt_recovered_from'].field_config or {})
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        f = self._fields()
        self.assertEqual(f['hbt_theft_types'].parent_field_key, MIG.LIST)
        self.assertNotIn('hbt_recovered_props', f)
