import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.cases.models import CaseRecord
from apps.core.tenancy import TenantContext
from apps.crimetab.models import CaseCategory, CaseExtraFieldValue, CategoryFieldTemplate, FieldTemplate, OptionValue
from apps.crimetab.services.dynamic_form_service import get_form_definition
from apps.crimetab.services.table_field_values import table_values_for_case
from apps.crimetab.views import _save_case_child_entities

TEMPLATE = 'Prohibition Extra Fields'
LIQUORS = {'proh_homemade': 'Homemade Liquor', 'proh_country': 'Country Liquor (Desi Daru)',
           'proh_foreign': 'Foreign Liquor', 'proh_other': 'Other'}
# The five fields of each liquor's line, in order
LINE = ['sample', 'fsl_sent', 'fsl_report', 'seized', 'disposal']


def _migrate(name):
    importlib.import_module(f'apps.crimetab.migrations.{name}').forwards(django_apps, None)


class ProhibitionExtraFieldTests(TestCase):
    """Prohibition liquor seizure fields come from a database template; answers are rows in case_extra_field_values."""

    def setUp(self):
        self.prohibition = CaseCategory.objects.filter(category_code='602').first() or \
            CaseCategory.objects.create(category_name='Prohibition', category_code='602')
        # On a migrated database 0283 / 0284 already ran: undo them first, or 0148
        # puts the retired fields back and 0283 moves a second copy to the old template
        for name in ('0284_prohibition_no_preventive', '0283_prohibition_liquor_row'):
            importlib.import_module(f'apps.crimetab.migrations.{name}').backwards(django_apps, None)
        for name in ('0148_prohibition_extra_fields', '0282_prohibition_liquor_other',
                     '0283_prohibition_liquor_row', '0284_prohibition_no_preventive'):
            _migrate(name)
        self.tmpl = FieldTemplate.objects.get(template_name=TEMPLATE)

    def field(self, key):
        return self.tmpl.fields.get(field_key=key)

    def test_seized_liquor_label_and_other_option(self):
        self.assertEqual(self.field('proh_liquor_types').field_label, 'Seized Liquor')
        self.assertEqual(
            list(OptionValue.objects.filter(option_group='prohibition_liquor_types', is_active=True)
                 .values_list('option_value', flat=True)),
            ['Homemade Liquor', 'Country Liquor (Desi Daru)', 'Foreign Liquor', 'Other'])
        name = self.field('proh_other_name')
        self.assertEqual((name.depends_on_field_key, name.depends_on_value), ('proh_liquor_types', 'Other'))
        self.assertEqual(name.display_order, 2011)

    def test_form_definition_has_prohibition_fields(self):
        self.assertTrue(CategoryFieldTemplate.objects.filter(category=self.prohibition, template=self.tmpl).exists())
        keys = {f['field_key'] for f in get_form_definition(self.prohibition.category_id)['fields']}
        for prefix in LIQUORS:
            for suffix in LINE + ['fsl_sent_date', 'fsl_report_date', 'seized_unit', 'seized_unit_other',
                                  'destroyed_date', 'disposal_other_date']:
                self.assertIn(f'{prefix}_{suffix}', keys)
            # Replaced by the line
            for suffix in ('sample_taken', 'unit', 'quantity'):
                self.assertNotIn(f'{prefix}_{suffix}', keys)
        self.assertIn('proh_liquor_types', keys)
        # No Preventive tab: Section 93 moved to the unused old template
        self.assertFalse({'proh_section_93', 'proh_section_93_date'} & keys)
        self.assertEqual(
            set(self.tmpl.fields.values_list('section', flat=True).distinct()), {'Seized Liquor'})
        old = FieldTemplate.objects.get(template_name='Prohibition Extra Fields (old)')
        self.assertTrue(old.fields.filter(field_key='proh_section_93').exists())

    def test_each_liquor_has_one_line(self):
        for prefix, liquor in LIQUORS.items():
            members = [self.field(f'{prefix}_{s}') for s in LINE]
            self.assertEqual([m.field_config.get('row') for m in members], [prefix] * 5)
            self.assertEqual([m.display_order for m in members], sorted(m.display_order for m in members))
            for m in members:
                self.assertEqual((m.depends_on_field_key, m.depends_on_value), ('proh_liquor_types', liquor))
            sample, sent, report, seized, disposal = members
            self.assertEqual(sample.options_source, '/api/options/prohibition_quantity_units/')
            self.assertTrue(sample.field_config['no_number'])
            self.assertEqual(sent.field_config['locked_until'], f'{prefix}_sample')
            self.assertEqual(report.field_config['locked_until'], f'{prefix}_fsl_sent')
            self.assertEqual(seized.field_type, 'checkbox')

            def opens(key):
                f = self.field(key)
                return f.depends_on_field_key, f.depends_on_value

            self.assertEqual(opens(f'{prefix}_fsl_sent_date'), (f'{prefix}_fsl_sent', 'Yes'))
            self.assertEqual(opens(f'{prefix}_fsl_report_date'), (f'{prefix}_fsl_report', 'Yes'))
            self.assertEqual(opens(f'{prefix}_seized_unit'), (f'{prefix}_seized', None))
            self.assertEqual(opens(f'{prefix}_seized_unit_other'), (f'{prefix}_seized_unit', 'Other'))
            self.assertEqual(opens(f'{prefix}_destroyed_date'), (f'{prefix}_disposal', 'Destroyed'))
            self.assertEqual(opens(f'{prefix}_disposal_other_date'), (f'{prefix}_disposal', 'Other'))
        for group, values in (('prohibition_seized_units', ['Bottle', 'Can', 'Liter', 'Other']),
                              ('prohibition_disposal', ['Destroyed', 'Other'])):
            self.assertEqual(list(OptionValue.objects.filter(option_group=group)
                                  .values_list('option_value', flat=True)), values)

    def test_replaced_fields_keep_their_answers_and_destroyed_date_gets_disposal(self):
        old = FieldTemplate.objects.get(template_name='Prohibition Extra Fields (old)')
        self.assertFalse(CategoryFieldTemplate.objects.filter(template=old).exists())
        # Undo the line to save answers the old way, then run 0283 again
        for f in self.tmpl.fields.filter(field_key='proh_country_destroyed_date'):
            f.depends_on_field_key, f.depends_on_value = 'proh_liquor_types', 'Country Liquor (Desi Daru)'
            f.save()
        old.fields.update(template=self.tmpl)
        with TenantContext('maharashtra'):
            case = CaseRecord.objects.create(
                id='PROH_TEST_OLD', case_number='CR/PROH_TEST_OLD', title='TEST PROHIBITION',
                sub_category='Prohibition', module_key='form_1_5', station_name='TEST Station')
            for key, value in (('proh_country_quantity', '15'), ('proh_country_destroyed_date', '05/12/2026')):
                CaseExtraFieldValue.objects.create(case=case, field_def=self.field(key), field_value=value)

            _migrate('0283_prohibition_liquor_row')

            rows = {v.field_def.field_key: (v.field_def.template.template_name, v.field_value)
                    for v in CaseExtraFieldValue.objects.filter(case=case).select_related('field_def__template')}
            self.assertEqual(rows['proh_country_quantity'], ('Prohibition Extra Fields (old)', '15'))
            self.assertEqual(rows['proh_country_destroyed_date'], (TEMPLATE, '05/12/2026'))
            self.assertEqual(rows['proh_country_disposal'], (TEMPLATE, 'Destroyed'))

    def test_values_saved_as_table_rows_and_loaded_back(self):
        values = {
            'proh_liquor_types': ['Country Liquor (Desi Daru)', 'Foreign Liquor'],
            'proh_country_sample': 'Liter', 'proh_country_fsl_sent': 'Yes',
            'proh_country_fsl_sent_date': '28/10/2026',
            'proh_country_seized': 'true', 'proh_country_seized_unit': 'Bottle',
            'proh_country_disposal': 'Destroyed', 'proh_country_destroyed_date': '30/10/2026',
            'proh_foreign_seized': 'true', 'proh_foreign_seized_unit': 'Other',
            'proh_foreign_seized_unit_other': 'Pouch',
            'proh_foreign_disposal': 'Other', 'proh_foreign_disposal_other_date': '31/10/2026',
        }
        with TenantContext('maharashtra'):
            case = CaseRecord.objects.create(
                id='PROH_TEST_1', case_number='CR/PROH_TEST_1', title='TEST PROHIBITION', sub_category='Prohibition',
                module_key='form_1_5', station_name='TEST Station', extra_fields={**values, 'keep_me': 'yes'})
            _save_case_child_entities(case, {**values, 'extra_fields': {**values, 'keep_me': 'yes'}})

            rows = {(v.field_def.field_key, v.row_no): v.field_value
                    for v in CaseExtraFieldValue.objects.filter(case=case).select_related('field_def')}
            self.assertEqual(rows[('proh_liquor_types', 1)], 'Foreign Liquor')
            self.assertEqual(rows[('proh_country_sample', 0)], 'Liter')
            self.assertEqual(rows[('proh_foreign_seized_unit_other', 0)], 'Pouch')

            case.refresh_from_db()
            self.assertEqual(case.extra_fields.get('keep_me'), 'yes')
            self.assertEqual(table_values_for_case(case), values)
