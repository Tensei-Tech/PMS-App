import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

MIG = importlib.import_module('apps.crimetab.migrations.0220_theft_precious_metal_no_ornament_name')


class TheftPreciousMetalNoOrnamentNameTests(TestCase):
    """0220: Theft Precious Metal items lose Name of Ornament; the name box is relabelled."""

    def setUp(self):
        tmpl, _ = FieldTemplate.objects.get_or_create(template_name=MIG.TEMPLATE_NAME)
        FieldTemplateField.objects.get_or_create(
            template=tmpl, field_key=MIG.REMOVED_KEY, defaults=dict(MIG.REMOVED_ROW))
        # update_or_create: on a migrated database the real row already
        # exists; the test starts from its own config
        FieldTemplateField.objects.update_or_create(
            template=tmpl, field_key=MIG.NAME_KEY,
            defaults={'field_label': 'Name of Stolen Property', 'field_source': 'custom',
                      'field_type': 'text', 'is_required': False,
                      'parent_field_key': 'theft_stolen_props', 'field_config': {'x': 1}})
        MIG.forwards(django_apps, None)

    def _fields(self):
        return {f.field_key: f for f in
                FieldTemplateField.objects.filter(template__template_name=MIG.TEMPLATE_NAME)}

    def test_removed_and_relabelled(self):
        f = self._fields()
        self.assertNotIn(MIG.REMOVED_KEY, f)
        self.assertEqual(f[MIG.NAME_KEY].field_config,
                         {'x': 1, 'type_labels': {'Precious Metal / Jewellery':
                                                  'Name of Property / Ornaments'}})
        self.assertEqual(f[MIG.NAME_KEY].field_label, 'Name of Stolen Property')

    def test_backwards_and_forwards_again(self):
        MIG.backwards(django_apps, None)
        f = self._fields()
        self.assertEqual(f[MIG.REMOVED_KEY].field_label, 'Name of Ornament')
        self.assertEqual(f[MIG.NAME_KEY].field_config, {'x': 1})
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        self.assertNotIn(MIG.REMOVED_KEY, self._fields())
