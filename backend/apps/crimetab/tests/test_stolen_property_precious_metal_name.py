import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

MIG = importlib.import_module('apps.crimetab.migrations.0221_stolen_property_precious_metal_name')
LABELS = {'Precious Metal / Jewellery': 'Name of Property / Ornaments'}


class StolenPropertyPreciousMetalNameTests(TestCase):
    """0221: Robbery / Dacoity loses Name of Ornament; Robbery and HBT name boxes relabelled."""

    def setUp(self):
        for tmpl_name, key in MIG.NAME_KEYS.items():
            tmpl, _ = FieldTemplate.objects.get_or_create(template_name=tmpl_name)
            # update_or_create: on a migrated database the real row already
            # exists; the test starts from its own config
            FieldTemplateField.objects.update_or_create(
                template=tmpl, field_key=key,
                defaults={'field_label': 'Name of Property', 'field_source': 'custom',
                          'field_type': 'text', 'is_required': False, 'field_config': {'x': 1}})
        FieldTemplateField.objects.get_or_create(
            template=FieldTemplate.objects.get(template_name=MIG.ROBBERY),
            field_key=MIG.REMOVED_KEY, defaults=dict(MIG.REMOVED_ROW))
        MIG.forwards(django_apps, None)

    def _field(self, tmpl_name, key):
        return FieldTemplateField.objects.filter(
            template__template_name=tmpl_name, field_key=key).first()

    def test_removed_and_relabelled(self):
        self.assertIsNone(self._field(MIG.ROBBERY, MIG.REMOVED_KEY))
        for tmpl_name, key in MIG.NAME_KEYS.items():
            self.assertEqual(self._field(tmpl_name, key).field_config,
                             {'x': 1, 'type_labels': LABELS}, tmpl_name)

    def test_backwards_and_forwards_again(self):
        MIG.backwards(django_apps, None)
        self.assertEqual(self._field(MIG.ROBBERY, MIG.REMOVED_KEY).field_label,
                         '1. Name of Ornament')
        for tmpl_name, key in MIG.NAME_KEYS.items():
            self.assertEqual(self._field(tmpl_name, key).field_config, {'x': 1})
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        self.assertIsNone(self._field(MIG.ROBBERY, MIG.REMOVED_KEY))
