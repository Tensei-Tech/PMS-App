import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.cases.models import CaseRecord
from apps.core.tenancy import TenantContext
from apps.crimetab.models import CaseCategory, CategoryFieldTemplate, FieldTemplate, FieldTemplateField
from apps.crimetab.services.table_field_values import table_values_for_case
from apps.crimetab.views import _save_case_child_entities

M0114 = importlib.import_module('apps.crimetab.migrations.0114_murder_extra_fields')
MIG = importlib.import_module('apps.crimetab.migrations.0219_murder_deceased_persons_known_unknown')


class MurderDeceasedPersonsTests(TestCase):
    """0219: Murder deceased persons, each Known or Unknown."""

    def setUp(self):
        if not FieldTemplate.objects.filter(template_name=MIG.TEMPLATE_NAME).exists():
            M0114.forwards(django_apps, None)
        MIG.forwards(django_apps, None)

    def _fields(self):
        return {f.field_key: f
                for f in FieldTemplateField.objects.filter(template__template_name=MIG.TEMPLATE_NAME)}

    def test_list_with_header_switch(self):
        g = self._fields()[MIG.GROUP_KEY]
        self.assertEqual((g.field_type, g.section), ('repeating_group', 'Deceased Details'))
        self.assertEqual(g.field_config['card_columns'], 4)
        self.assertEqual(g.field_config['header_switch'],
                         {'field': MIG.IDENTITY_KEY, 'options': ['Known', 'Unknown']})
        self.assertEqual(self._fields()[MIG.IDENTITY_KEY].parent_field_key, MIG.GROUP_KEY)

    def test_known_and_unknown_fields_in_the_card(self):
        f = self._fields()
        for key, label in MIG.KNOWN_LABELS.items():
            self.assertEqual((f[key].parent_field_key, f[key].depends_on_field_key,
                              f[key].depends_on_value, f[key].field_label),
                             (MIG.GROUP_KEY, MIG.IDENTITY_KEY, 'Known', label), key)
        for label, key, ftype, _ in MIG.UNKNOWN_FIELDS:
            self.assertEqual((f[key].parent_field_key, f[key].depends_on_value, f[key].field_type),
                             (MIG.GROUP_KEY, 'Unknown', ftype), key)
            self.assertFalse(f[key].is_required, key)
        self.assertEqual(f['murder_deceased_mobile'].field_type, 'mobile')
        self.assertEqual(f['murder_body_funeral_relative'].field_type, 'checkbox')
        # Post-Mortem & FSL stays a case-level tab
        self.assertFalse(f['murder_postmortem'].parent_field_key)

    def test_two_persons_saved_per_row(self):
        cat = CaseCategory.objects.filter(category_name='Murder').first() or \
            CaseCategory.objects.create(category_name='Murder', category_code='TEST_MURDER_DP')
        CategoryFieldTemplate.objects.get_or_create(
            category=cat, template=FieldTemplate.objects.get(template_name=MIG.TEMPLATE_NAME))
        values = {MIG.GROUP_KEY: [
            {MIG.IDENTITY_KEY: 'Known', 'murder_deceased_name': 'Ramesh Patil'},
            {MIG.IDENTITY_KEY: 'Unknown', 'murder_unknown_height': '5 ft 6 in',
             'murder_gazette': True},
        ]}
        with TenantContext('maharashtra'):
            case = CaseRecord.objects.create(
                id='MURDER_DP_1', case_number='CR/MURDER_DP_1', title='TEST', sub_category='Murder',
                module_key='form_1_5', station_name='TEST Station', extra_fields=dict(values))
            _save_case_child_entities(case, {**values, 'extra_fields': dict(values)})
            rows = table_values_for_case(case)[MIG.GROUP_KEY]
            self.assertEqual([r[MIG.IDENTITY_KEY] for r in rows], ['Known', 'Unknown'])
            self.assertEqual(rows[0]['murder_deceased_name'], 'Ramesh Patil')
            self.assertEqual(rows[1]['murder_unknown_height'], '5 ft 6 in')
            self.assertEqual(rows[1]['murder_gazette'], 'Yes')

    def test_backwards_and_forwards_again(self):
        MIG.backwards(django_apps, None)
        f = self._fields()
        self.assertFalse(set(MIG.NEW_KEYS) & set(f))
        self.assertEqual((f['murder_deceased_name'].field_label, f['murder_deceased_name'].parent_field_key),
                         ('Deceased Name', None))
        self.assertIsNone(f['murder_deceased_name'].depends_on_field_key)
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        f = self._fields()
        self.assertEqual(f['murder_deceased_name'].parent_field_key, MIG.GROUP_KEY)
        self.assertEqual(
            FieldTemplateField.objects.filter(template__template_name=MIG.TEMPLATE_NAME,
                                              field_key=MIG.GROUP_KEY).count(), 1)
