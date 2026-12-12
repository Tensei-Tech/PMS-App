import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.cases.models import CaseRecord
from apps.crimetab.models.dynamic_engine import (
    CaseExtraFieldValue, CategoryFieldTemplate, FieldTemplate, FieldTemplateField,
)
from apps.crimetab.models.groupings import CaseCategory, CaseCategoryGroup
from apps.crimetab.services.table_field_values import save_table_values, table_values_for_case

caw = importlib.import_module('apps.crimetab.migrations.0115_crime_against_women_extra_fields')
pocso = importlib.import_module('apps.crimetab.migrations.0110_pocso_extra_fields')
victims = importlib.import_module('apps.crimetab.migrations.0281_multiple_victims')


class MultipleVictimsTests(TestCase):
    """POCSO and CAW victim fields are one repeating list: one row per victim."""

    def setUp(self):
        group, _ = CaseCategoryGroup.objects.get_or_create(
            group_id=1, defaults={'group_name': '1 to 5', 'group_code': 'I TO V', 'display_order': 1})
        self.cat = CaseCategory.objects.create(
            group=group, category_name='TEST CAW Victims', category_code='TEST_CAW_V', display_order=1)
        caw.forwards(django_apps, None)
        pocso.forwards(django_apps, None)
        victims.forwards(django_apps, None)
        victims.forwards(django_apps, None)  # idempotent
        tmpl = FieldTemplate.objects.get(template_name='Crime Against Women Extra Fields')
        CategoryFieldTemplate.objects.get_or_create(category=self.cat, template=tmpl)

    def _field(self, key):
        return FieldTemplateField.objects.get(field_key=key)

    def test_victim_fields_belong_to_the_list(self):
        for list_key, name_key in (('caw_victims', 'caw_victim_name'),
                                   ('pocso_victims', 'pocso_victim_name')):
            group = self._field(list_key)
            self.assertEqual(group.field_type, 'repeating_group')
            self.assertEqual(group.field_config['add_label'], 'Add victim')
            self.assertTrue(group.field_config['fold_on_add'])
            self.assertEqual(group.field_config['title_field'], name_key)
            self.assertEqual(self._field(name_key).parent_field_key, list_key)
            # Comes before its fields in the form
            self.assertLess(group.display_order, self._field(name_key).display_order)
        # Fields of other sections stay outside the list
        self.assertIsNone(self._field('caw_victim_medical').parent_field_key)
        self.assertEqual(FieldTemplateField.objects.filter(field_key='caw_victims').count(), 1)

    def _case(self):
        return CaseRecord.objects.create(
            id=99281, case_number='CR/99281', title='TEST CAW', sub_category=self.cat.category_name,
            module_key='form_1_5', station_name='TEST Station', extra_fields={})

    def test_two_victims_saved_and_read_back(self):
        case = self._case()
        save_table_values(case, {'caw_victims': [
            {'caw_victim_name': 'ABC 1', 'caw_victim_gender': 'Female'},
            {'caw_victim_name': 'ABC 89', 'caw_victim_caste': 'TEST'},
            {},  # empty card: not saved
        ]})
        rows = table_values_for_case(case)['caw_victims']
        self.assertEqual(rows, [
            {'caw_victim_name': 'ABC 1', 'caw_victim_gender': 'Female'},
            {'caw_victim_name': 'ABC 89', 'caw_victim_caste': 'TEST'},
        ])

    def test_victim_saved_before_is_the_first_of_the_list(self):
        case = self._case()
        CaseExtraFieldValue.objects.create(case=case, field_def=self._field('caw_victim_name'),
                                           row_no=0, field_value='ABC 5')
        self.assertEqual(table_values_for_case(case)['caw_victims'],
                         [{'caw_victim_name': 'ABC 5'}])

    def test_backwards_keeps_the_first_victim(self):
        case = self._case()
        save_table_values(case, {'caw_victims': [
            {'caw_victim_name': 'ABC 1'}, {'caw_victim_name': 'ABC 2'}]})
        victims.backwards(django_apps, None)
        self.assertFalse(FieldTemplateField.objects.filter(field_key='caw_victims').exists())
        self.assertIsNone(self._field('caw_victim_name').parent_field_key)
        self.assertEqual(table_values_for_case(case).get('caw_victim_name'), 'ABC 1')
        victims.forwards(django_apps, None)
