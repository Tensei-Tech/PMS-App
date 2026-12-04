import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import CaseCategory, CaseCategoryGroup, FieldTemplateField
from apps.crimetab.services.dynamic_form_service import get_form_definition

CAW = importlib.import_module('apps.crimetab.migrations.0115_crime_against_women_extra_fields')
MIG = importlib.import_module('apps.crimetab.migrations.0262_caw_statements_card')


class CawStatementsCardTests(TestCase):
    """0262: seven labelled ticks; two fields hidden, not deleted."""

    def setUp(self):
        group, _ = CaseCategoryGroup.objects.get_or_create(
            group_id=1, defaults={'group_name': '1 to 5', 'group_code': 'I TO V', 'display_order': 1})
        self.women = CaseCategory.objects.filter(category_code='STAND_WOMEN').first() or \
            CaseCategory.objects.create(group=group, category_name='TEST Crime Against Women',
                                        category_code='STAND_WOMEN', display_order=1)
        MIG.backwards(django_apps, None)   # on a migrated database 0262 already ran
        CAW.forwards(django_apps, None)

    def _shown(self):
        return [f for f in get_form_definition(self.women.pk)['fields']
                if f['section'] == CAW.STATEMENTS]

    def test_card_and_back(self):
        before = [f['field_key'] for f in self._shown()]
        self.assertTrue(set(MIG.HIDDEN) <= set(before))

        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        shown = self._shown()
        self.assertEqual(
            [(f['field_label'], f['field_config']['check_text']) for f in shown], [
                ('Medical of Victim', 'Done'), ('Medical of Accused', 'Done'),
                ("Victim's Statement", 'Taken'), ('Lady Officer Statement', 'Taken'),
                ('CWC Statement', 'Taken'), ('Counselling', 'Done'),
                ('164 CrPC / 183 BNSS Statement', 'Taken')])
        self.assertTrue(all(f['field_type'] == 'radio' for f in shown))
        # Hidden only: the fields, and so their saved answers, are still there
        self.assertEqual(
            FieldTemplateField.objects.filter(field_key__in=MIG.HIDDEN).count(), 2)

        MIG.backwards(django_apps, None)
        self.assertEqual([f['field_key'] for f in self._shown()], before)


PM = importlib.import_module('apps.crimetab.migrations.0263_caw_postmortem_dates')


class CawPostMortemDatesTests(TestCase):
    """0263: a date for each of the four Post-Mortem ticks; DNA fields unchanged."""

    def setUp(self):
        PM.backwards(django_apps, None)   # on a migrated database 0263 already ran
        CAW.forwards(django_apps, None)

    def _fields(self):
        return {f.field_key: (f.field_label, f.field_type, f.depends_on_field_key)
                for f in FieldTemplateField.objects.filter(
                    template__template_name=PM.TEMPLATE_NAME, section=PM.SECTION)}

    def test_dates_and_back(self):
        before = self._fields()
        PM.forwards(django_apps, None)
        PM.forwards(django_apps, None)   # idempotent
        after = self._fields()
        self.assertEqual(len(after), len(before) + 4)
        for key, (_old, label) in PM.TICKS.items():
            self.assertEqual(after[key], (label, 'radio', before[key][2]))
            self.assertEqual(after[f'{key}_date'], (f'{label} Date', 'date', key))
        for key in set(before) - set(PM.TICKS):
            self.assertEqual(after[key], before[key])

        PM.backwards(django_apps, None)
        self.assertEqual(self._fields(), before)


STEPS = importlib.import_module('apps.crimetab.migrations.0264_caw_dna_steps')


class CawDnaStepsTests(TestCase):
    """0264: the DNA questions as steps, with a date for each FSL step."""

    def setUp(self):
        STEPS.backwards(django_apps, None)   # on a migrated database 0264 already ran
        CAW.forwards(django_apps, None)

    _fields = CawPostMortemDatesTests._fields

    def test_steps_and_back(self):
        before = self._fields()
        STEPS.forwards(django_apps, None)
        STEPS.forwards(django_apps, None)   # idempotent
        after = self._fields()
        self.assertEqual({k: after[k] for k in before}, before)
        self.assertEqual(set(after) - set(before), {f'{k}_date' for k in STEPS.DATED})
        self.assertEqual(after['caw_victim_fsl_sent_date'],
                         ('Victim Sample Sent to FSL Date', 'date', 'caw_victim_fsl_sent'))
        for key, config in STEPS.STEPS.items():
            self.assertEqual(FieldTemplateField.objects.get(
                template__template_name=STEPS.TEMPLATE_NAME, field_key=key).field_config, config)

        STEPS.backwards(django_apps, None)
        self.assertEqual(self._fields(), before)
