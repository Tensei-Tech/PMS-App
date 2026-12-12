import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplateField

CAW = importlib.import_module('apps.crimetab.migrations.0115_crime_against_women_extra_fields')
MIG = importlib.import_module('apps.crimetab.migrations.0258_caw_victims_tab')
# 0281 puts the victim fields in a "caw_victims" list; these tests check them before that
VICTIMS = importlib.import_module('apps.crimetab.migrations.0281_multiple_victims')


class CawVictimsTabTests(TestCase):
    """0258: "Victims" tab, no "Victim" in its labels, no Aadhaar / PAN."""

    def setUp(self):
        # Start as 0115 left it (on a migrated database 0258 and 0281 already ran)
        VICTIMS.backwards(django_apps, None)
        MIG.backwards(django_apps, None)
        CAW.forwards(django_apps, None)

    def _fields(self):
        return {f.field_key: f for f in FieldTemplateField.objects.filter(
            template__template_name=MIG.TEMPLATE_NAME)}

    def test_victims_tab_and_back(self):
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        fields = self._fields()
        for key in MIG.REMOVED:
            self.assertNotIn(key, fields)
        self.assertEqual(fields['caw_victim_name'].field_label, 'Name')
        self.assertEqual(fields['caw_victim_mobile'].field_label, 'Mobile')
        self.assertEqual(fields['caw_victim_address'].field_label, 'Address')
        self.assertEqual(fields['caw_age_proof'].field_label, 'Age Proof')
        self.assertFalse(any(f.section == MIG.OLD_SECTION for f in fields.values()))
        self.assertEqual(fields['caw_victim_age'].section, MIG.NEW_SECTION)
        # Other tabs keep their names and labels
        self.assertEqual(fields['caw_victim_dna'].field_label, 'DNA Sample of Victim Taken')
        self.assertEqual(fields['caw_victim_dna'].section, CAW.DNA)

        MIG.backwards(django_apps, None)
        fields = self._fields()
        self.assertEqual(fields['caw_victim_name'].field_label, 'Victim Name')
        self.assertEqual(fields['caw_victim_name'].section, MIG.OLD_SECTION)
        self.assertEqual(fields['caw_victim_pan'].field_label, 'Victim PAN')
        self.assertEqual(fields['caw_victim_aadhaar'].field_type, 'aadhaar')


NO_PROOF = importlib.import_module('apps.crimetab.migrations.0259_caw_no_age_proof')


class CawNoAgeProofTests(TestCase):
    """0259: the Victims tab has no Age Proof (nor its Other box)."""

    def setUp(self):
        VICTIMS.backwards(django_apps, None)
        NO_PROOF.backwards(django_apps, None)
        MIG.backwards(django_apps, None)
        CAW.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # 0258 first, as on the database

    def _keys(self):
        return list(FieldTemplateField.objects.filter(
            template__template_name=MIG.TEMPLATE_NAME, section=MIG.NEW_SECTION,
        ).order_by('display_order').values_list('field_key', flat=True))

    def test_no_age_proof_and_back(self):
        NO_PROOF.forwards(django_apps, None)
        NO_PROOF.forwards(django_apps, None)   # idempotent
        # (which fields, not their order: a field put back by a test gets
        # 0115's order, the others were renumbered later)
        self.assertCountEqual(self._keys(), [
            'caw_victim_name', 'caw_victim_age', 'caw_victim_gender',
            'caw_victim_occupation', 'caw_victim_mobile', 'caw_victim_religion',
            'caw_victim_caste', 'caw_relation_to_accused', 'caw_relation_other',
            'caw_victim_address'])

        NO_PROOF.backwards(django_apps, None)
        self.assertIn('caw_age_proof', self._keys())
        self.assertIn('caw_age_proof_other', self._keys())


NO_RELATION = importlib.import_module(
    'apps.crimetab.migrations.0260_caw_relation_to_accused_cards')


LAYOUT = importlib.import_module('apps.crimetab.migrations.0261_caw_victim_card_layout')


class CawNoRelationTests(TestCase):
    """0260: Relation to Accused leaves the Victims tab (the Accused cards ask it)."""

    def setUp(self):
        LAYOUT.backwards(django_apps, None)   # 0261 already ran on a migrated database
        NO_RELATION.backwards(django_apps, None)
        CawNoAgeProofTests.setUp(self)
        NO_PROOF.forwards(django_apps, None)   # 0259 first, as on the database

    _keys = CawNoAgeProofTests._keys

    def test_no_relation_and_back(self):
        NO_RELATION.forwards(django_apps, None)
        NO_RELATION.forwards(django_apps, None)   # idempotent
        self.assertEqual(self._keys(), [
            'caw_victim_name', 'caw_victim_age', 'caw_victim_gender',
            'caw_victim_occupation', 'caw_victim_mobile', 'caw_victim_religion',
            'caw_victim_caste', 'caw_victim_address'])

        NO_RELATION.backwards(django_apps, None)
        self.assertIn('caw_relation_to_accused', self._keys())
        self.assertIn('caw_relation_other', self._keys())


class CawVictimCardLayoutTests(TestCase):
    """0261: card order, Major / Minor age, Religion choices, Mobile Number tick."""

    def setUp(self):
        CawNoRelationTests.setUp(self)
        NO_RELATION.forwards(django_apps, None)   # 0260 first, as on the database

    _keys = CawNoAgeProofTests._keys
    _fields = CawVictimsTabTests._fields

    def test_layout_and_back(self):
        before = self._keys()
        LAYOUT.forwards(django_apps, None)
        LAYOUT.forwards(django_apps, None)   # idempotent
        self.assertEqual(self._keys(), [
            'caw_victim_name', 'caw_victim_age', 'caw_victim_gender',
            'caw_victim_religion', 'caw_victim_caste', 'caw_victim_occupation',
            'caw_victim_mobile', 'caw_victim_address'])
        f = self._fields()
        self.assertEqual(f['caw_victim_age'].field_type, 'number')
        self.assertEqual(f['caw_victim_age'].field_config,
                         {'adult_from': 18, 'minor_form': 'POCSO'})
        self.assertEqual(f['caw_victim_religion'].field_config['choices'], LAYOUT.RELIGIONS)
        self.assertEqual((f['caw_victim_mobile'].field_label, f['caw_victim_mobile'].field_type),
                         ('Mobile Number', 'checkbox'))

        LAYOUT.backwards(django_apps, None)
        self.assertEqual(self._keys(), before)
        f = self._fields()
        self.assertEqual((f['caw_victim_mobile'].field_label, f['caw_victim_mobile'].field_type),
                         ('Mobile', 'mobile'))
        self.assertIsNone(f['caw_victim_age'].field_config)
