import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

MIG = importlib.import_module('apps.crimetab.migrations.0225_stolen_property_recovery_note')


class StolenPropertyRecoveryNoteTests(TestCase):
    """0225: Recovered Details text for the Totally / Partially recovered tick."""

    def setUp(self):
        for tmpl_name in MIG.PLANS:
            FieldTemplate.objects.get_or_create(template_name=tmpl_name)
        MIG.forwards(django_apps, None)

    def test_added_backwards_and_again(self):
        for tmpl_name, (lst, sec, key, order) in MIG.PLANS.items():
            f = FieldTemplateField.objects.get(template__template_name=tmpl_name, field_key=key)
            self.assertEqual((f.field_label, f.field_type, f.parent_field_key, f.section,
                              f.display_order, f.field_config, f.is_required),
                             ('Recovered Details', 'text', lst, sec, order,
                              {'part': 'recovery', 'extent_note': True}, False), tmpl_name)
        MIG.backwards(django_apps, None)
        for tmpl_name, (_l, _s, key, _o) in MIG.PLANS.items():
            self.assertFalse(FieldTemplateField.objects.filter(
                template__template_name=tmpl_name, field_key=key).exists())
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        for tmpl_name, (_l, _s, key, _o) in MIG.PLANS.items():
            self.assertEqual(FieldTemplateField.objects.filter(
                template__template_name=tmpl_name, field_key=key).count(), 1)
