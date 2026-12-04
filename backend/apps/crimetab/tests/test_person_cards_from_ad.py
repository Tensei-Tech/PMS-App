import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.cases.models import CaseRecord
from apps.core.tenancy import TenantContext
from apps.crimetab.models import CaseCategory, CategoryFieldTemplate, FieldTemplate, FieldTemplateField
from apps.crimetab.services.dynamic_form_service import get_form_definition
from apps.crimetab.services.table_field_values import table_values_for_case
from apps.crimetab.views import _save_case_child_entities

MIG = importlib.import_module('apps.crimetab.migrations.0265_person_cards_from_ad')
MURDER = importlib.import_module('apps.crimetab.migrations.0114_murder_extra_fields')
DACOITY = importlib.import_module('apps.crimetab.migrations.0143_robbery_dacoity_extra_fields')


class PersonCardsFromAdTests(TestCase):
    """0265: five tabs share the Injured, Deceased, Post Mortem and FSL / CA cards."""

    def setUp(self):
        self.cats = {
            name: CaseCategory.objects.filter(category_code=code).first()
            or CaseCategory.objects.create(category_name=name, category_code=code)
            for code, name in {**MIG.CATEGORIES, '115': 'IPC (A) 304'}.items()
        }
        for template, mig, names in (
            ('Murder Section Extra Fields', MURDER, ('Murder', 'IPC (A) 304')),
            ('Robbery / Dacoity Extra Fields', DACOITY, ('Dacoity', 'Robbery')),
        ):
            if not FieldTemplate.objects.filter(template_name=template).exists():
                mig.forwards(django_apps, None)
            for name in names:
                CategoryFieldTemplate.objects.get_or_create(
                    category=self.cats[name], template=FieldTemplate.objects.get(template_name=template))
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent

    def _fields(self, name):
        return {f['field_key']: f for f in get_form_definition(self.cats[name].category_id)['fields']}

    def test_five_tabs_have_the_new_cards_only(self):
        new = {row[0] for row in MIG._rows()}
        for name in MIG.CATEGORIES.values():
            fields = self._fields(name)
            self.assertTrue(new <= set(fields), name)
            old = [k for k in fields if k in MIG._replaced_keys(django_apps)]
            self.assertEqual(old, [], name)
        # Their other cards stay
        self.assertIn('murder_inquest_datetime', self._fields('Murder'))
        self.assertIn('rd_stolen_props', self._fields('Dacoity'))
        # IPC (A) 304 shares Murder's template and is not changed
        self.assertIn('murder_postmortem', self._fields('IPC (A) 304'))

    def test_every_field_waits_for_one_in_its_own_card(self):
        kids = {f.field_key: f for f in FieldTemplateField.objects.filter(
            template__template_name=MIG.TEMPLATE_NAME, parent_field_key__isnull=False)}
        for f in kids.values():
            for key in filter(None, (f.depends_on_field_key, f.field_config.get('pairs_with'))):
                other = kids[key]
                self.assertEqual((other.parent_field_key, other.field_config.get('tab')),
                                 (f.parent_field_key, f.field_config.get('tab')), f.field_key)

    def test_saved_and_loaded_back(self):
        values = {
            MIG.INJURED_GROUP: [{'case_injured_name': 'Vijay Patil'}],
            MIG.DECEASED_GROUP: [
                {MIG.IDENTITY_KEY: 'Known', 'case_deceased_name': 'Ramesh Patil',
                 'case_postmortem': True, 'case_postmortem_date': '04/12/2026 10:30',
                 'case_preserve': ['Viscera', 'Other'], 'case_preserve_other': 'Hair'},
                {MIG.IDENTITY_KEY: 'Unknown', 'case_unknown_height': '5 ft 6 in'},
            ],
        }
        with TenantContext('maharashtra'):
            case = CaseRecord.objects.create(
                id='PCARDS_1', case_number='CR/PCARDS_1', title='TEST', sub_category='Dacoity',
                module_key='form_1_5', station_name='TEST Station', extra_fields=dict(values))
            _save_case_child_entities(case, {**values, 'extra_fields': dict(values)})
            saved = table_values_for_case(case)
        self.assertEqual(saved[MIG.INJURED_GROUP], values[MIG.INJURED_GROUP])
        first, second = saved[MIG.DECEASED_GROUP]
        self.assertEqual(first, {**values[MIG.DECEASED_GROUP][0],
                                 'case_postmortem': 'Yes', 'case_preserve': 'Viscera, Other'})
        self.assertEqual(second, values[MIG.DECEASED_GROUP][1])

    def test_backwards_shows_the_old_cards_again(self):
        MIG.backwards(django_apps, None)
        fields = self._fields('Murder')
        self.assertIn('murder_postmortem', fields)
        self.assertNotIn(MIG.DECEASED_GROUP, fields)
        self.assertFalse(FieldTemplate.objects.filter(template_name=MIG.TEMPLATE_NAME).exists())
