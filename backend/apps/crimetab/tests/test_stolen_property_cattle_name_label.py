import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

MIG = importlib.import_module('apps.crimetab.migrations.0226_stolen_property_cattle_name_label')
PRECIOUS = {'Precious Metal / Jewellery': 'Name of Property / Ornaments'}


class StolenPropertyCattleNameLabelTests(TestCase):
    """0226: the name box reads Cattle / Animal on cattle items."""

    def setUp(self):
        for tmpl_name, (key, _cattle) in MIG.PLANS.items():
            tmpl, _ = FieldTemplate.objects.get_or_create(template_name=tmpl_name)
            # update_or_create: on a migrated database the real row already
            # exists; the test starts from its own config
            FieldTemplateField.objects.update_or_create(
                template=tmpl, field_key=key,
                defaults={'field_label': 'Name of Property', 'field_source': 'custom',
                          'field_type': 'text', 'is_required': False,
                          'field_config': {'type_labels': dict(PRECIOUS)}})

    def _cfg(self, tmpl_name, key):
        return FieldTemplateField.objects.get(
            template__template_name=tmpl_name, field_key=key).field_config

    def test_forwards_keeps_precious_and_backwards(self):
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        for tmpl_name, (key, cattle) in MIG.PLANS.items():
            self.assertEqual(self._cfg(tmpl_name, key),
                             {'type_labels': {**PRECIOUS, cattle: 'Cattle / Animal'}})
        MIG.backwards(django_apps, None)
        for tmpl_name, (key, _cattle) in MIG.PLANS.items():
            self.assertEqual(self._cfg(tmpl_name, key), {'type_labels': PRECIOUS})
