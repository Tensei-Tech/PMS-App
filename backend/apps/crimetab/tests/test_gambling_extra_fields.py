import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.cases.models import CaseRecord
from apps.core.tenancy import TenantContext
from apps.crimetab.models import CaseCategory, CaseExtraFieldValue, CategoryFieldTemplate, FieldTemplate, OptionValue
from apps.crimetab.services.dynamic_form_service import get_form_definition
from apps.crimetab.services.table_field_values import table_values_for_case
from apps.crimetab.views import _save_case_child_entities

TEMPLATE = 'Gambling Extra Fields'


class GamblingExtraFieldTests(TestCase):
    """Gambling search-warrant fields come from a database template; answers are rows in case_extra_field_values."""

    def setUp(self):
        self.gambling = CaseCategory.objects.filter(category_code='603').first() or \
            CaseCategory.objects.create(category_name='Gambling', category_code='603')
        importlib.import_module('apps.crimetab.migrations.0149_gambling_extra_fields').forwards(django_apps, None)
        self.tmpl = FieldTemplate.objects.get(template_name=TEMPLATE)

    def test_form_definition_has_gambling_fields(self):
        self.assertTrue(CategoryFieldTemplate.objects.filter(category=self.gambling, template=self.tmpl).exists())
        keys = {f['field_key'] for f in get_form_definition(self.gambling.category_id)['fields']}
        for key in ('gmb_warrant_type', 'gmb_warrant_issued_by_name', 'gmb_warrant_issued_by_designation',
                    'gmb_spot_type', 'gmb_owner_name', 'gmb_owner_pan', 'gmb_owner_address',
                    'gmb_search_place_address', 'gmb_electricity_bill_taken', 'gmb_water_bill_taken',
                    'gmb_address_proof_details'):
            self.assertIn(key, keys)

    def test_field_names_have_no_numbers(self):
        mig = importlib.import_module('apps.crimetab.migrations.0285_gambling_labels_without_numbers')
        mig.forwards(django_apps, None)
        labels = dict(self.tmpl.fields.values_list('field_key', 'field_label'))
        self.assertEqual(labels['gmb_owner_name'], 'Name')
        self.assertEqual(labels['gmb_owner_address'], 'Address')
        self.assertEqual(labels['gmb_address_proof_details'], 'Address Proof / Search Details')
        self.assertFalse([v for v in labels.values() if v[:1].isdigit()])
        mig.backwards(django_apps, None)
        labels = dict(self.tmpl.fields.values_list('field_key', 'field_label'))
        self.assertEqual(labels['gmb_owner_name'], '1. Name')
        self.assertEqual(labels['gmb_address_proof_details'], '14. Address Proof / Search Details')

    def test_owner_address_same_as_crime_spot(self):
        mig = importlib.import_module('apps.crimetab.migrations.0288_gambling_owner_address_same_as_spot')
        mig.forwards(django_apps, None)
        mig.forwards(django_apps, None)  # idempotent
        tick = self.tmpl.fields.get(field_key='gmb_owner_address_same_as_spot')
        self.assertEqual((tick.field_type, tick.field_label), ('checkbox', 'Same as Crime Spot address'))
        self.assertEqual(tick.field_config, {'same_as_source': 'full_address',
                                             'same_as_target': 'gmb_owner_address'})
        self.assertEqual(tick.section, self.tmpl.fields.get(field_key='gmb_owner_address').section)
        mig.backwards(django_apps, None)
        self.assertFalse(self.tmpl.fields.filter(field_key='gmb_owner_address_same_as_spot').exists())

    def test_section_names_have_no_letters(self):
        mig = importlib.import_module('apps.crimetab.migrations.0287_gambling_sections_without_letters')

        def sections():
            return set(self.tmpl.fields.values_list('section', flat=True))

        mig.forwards(django_apps, None)
        self.assertEqual(sections(), {'Search Warrant', 'House / Property Owner Details',
                                      'Search / Property Details'})
        mig.backwards(django_apps, None)
        self.assertIn('A. House / Property Owner Details', sections())
        self.assertIn('B. Search / Property Details', sections())

    def test_search_warrant_on_one_line(self):
        mig = importlib.import_module('apps.crimetab.migrations.0286_gambling_search_warrant_line')

        def options(group):
            return list(OptionValue.objects.filter(option_group=group).order_by('display_order')
                        .values_list('option_value', flat=True))

        def field(key):
            return self.tmpl.fields.filter(field_key=key).first()

        mig.forwards(django_apps, None)
        mig.forwards(django_apps, None)  # idempotent
        self.assertIsNone(field('gmb_warrant_issued_by_name'))
        self.assertTrue(FieldTemplate.objects.get(template_name='Gambling Extra Fields (old)')
                        .fields.filter(field_key='gmb_warrant_issued_by_name').exists())
        issued, spot, other = (field('gmb_warrant_issued_by_designation'), field('gmb_spot_type'),
                               field('gmb_warrant_issued_by_other'))
        self.assertEqual((issued.field_label, issued.field_type), ('Issued By', 'dropdown'))
        self.assertEqual((issued.depends_on_field_key, issued.depends_on_value),
                         ('gmb_warrant_type', 'Search Warrant'))
        self.assertEqual((spot.field_type, spot.depends_on_value), ('dropdown', 'Search Warrant'))
        self.assertEqual((other.field_type, other.depends_on_field_key, other.depends_on_value),
                         ('text', 'gmb_warrant_issued_by_designation', 'Other'))
        self.assertEqual(options('gambling_warrant_issuers'), ['SDPO', 'ACP', 'DCP', 'Other'])
        self.assertEqual(options('gambling_spot_types'), ['Open', 'Close'])
        keys = {f['field_key'] for f in get_form_definition(self.gambling.category_id)['fields']}
        self.assertIn('gmb_warrant_issued_by_other', keys)
        self.assertNotIn('gmb_warrant_issued_by_name', keys)

        mig.backwards(django_apps, None)
        self.assertIsNotNone(field('gmb_warrant_issued_by_name'))
        self.assertIsNone(field('gmb_warrant_issued_by_other'))
        self.assertEqual(field('gmb_warrant_issued_by_designation').field_type, 'radio')
        self.assertEqual(options('gambling_warrant_issuers'), ['SDPO', 'ACP'])
        self.assertEqual(options('gambling_spot_types'), ['Close', 'Open'])

    def test_choice_lists(self):
        # The lists as 0149 made them: on a migrated database 0286 already changed them
        importlib.import_module('apps.crimetab.migrations.0286_gambling_search_warrant_line').backwards(
            django_apps, None)

        def options(group):
            return list(OptionValue.objects.filter(option_group=group).order_by('display_order')
                        .values_list('option_value', flat=True))
        self.assertEqual(options('gambling_warrant_types'), ['Search Warrant'])
        self.assertEqual(options('gambling_warrant_issuers'), ['SDPO', 'ACP'])
        self.assertEqual(options('gambling_spot_types'), ['Close', 'Open'])

    def test_values_saved_as_table_rows_and_loaded_back(self):
        values = {
            'gmb_warrant_type': 'Search Warrant', 'gmb_warrant_issued_by_name': 'R. Kulkarni',
            'gmb_warrant_issued_by_designation': 'SDPO', 'gmb_spot_type': 'Close',
            'gmb_owner_name': 'Mahesh Gawande', 'gmb_owner_age': '47', 'gmb_owner_gender': 'Male',
            'gmb_owner_address': 'Gandhi Nagar, Wardha',
            'gmb_search_place_address': 'Shed behind Gandhi Nagar market',
            'gmb_electricity_bill_taken': 'Yes', 'gmb_water_bill_taken': 'No',
        }
        with TenantContext('maharashtra'):
            case = CaseRecord.objects.create(
                id='GMB_TEST_1', case_number='CR/GMB_TEST_1', title='TEST GAMBLING', sub_category='Gambling',
                module_key='form_1_5', station_name='TEST Station', extra_fields={**values, 'keep_me': 'yes'})
            _save_case_child_entities(case, {**values, 'extra_fields': {**values, 'keep_me': 'yes'}})

            rows = {v.field_def.field_key: v.field_value
                    for v in CaseExtraFieldValue.objects.filter(case=case).select_related('field_def')}
            self.assertEqual(rows, values)

            case.refresh_from_db()
            self.assertEqual(case.extra_fields.get('keep_me'), 'yes')
            self.assertEqual(table_values_for_case(case), values)
