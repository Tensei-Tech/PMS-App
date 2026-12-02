import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

MIG = importlib.import_module('apps.crimetab.migrations.0223_stolen_property_value_label')


class StolenPropertyValueLabelTests(TestCase):
    """0223: Value of Ornament (₹) becomes Value (₹) in Theft and Robbery / Dacoity."""

    def setUp(self):
        for tmpl_name, (key, old) in MIG.PLANS.items():
            tmpl, _ = FieldTemplate.objects.get_or_create(template_name=tmpl_name)
            FieldTemplateField.objects.get_or_create(
                template=tmpl, field_key=key,
                defaults={'field_label': old, 'field_source': 'custom',
                          'field_type': 'number', 'is_required': False})

    def _label(self, tmpl_name, key):
        return FieldTemplateField.objects.get(
            template__template_name=tmpl_name, field_key=key).field_label

    def test_forwards_backwards(self):
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        for tmpl_name, (key, _old) in MIG.PLANS.items():
            self.assertEqual(self._label(tmpl_name, key), 'Value (₹)')
        MIG.backwards(django_apps, None)
        for tmpl_name, (key, old) in MIG.PLANS.items():
            self.assertEqual(self._label(tmpl_name, key), old)
