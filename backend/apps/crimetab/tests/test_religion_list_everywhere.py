"""Migration 0269: every Religion field picks from the same list."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

M = importlib.import_module('apps.crimetab.migrations.0269_religion_list_everywhere')


class ReligionListEverywhereTests(TestCase):
    def setUp(self):
        tmpl = FieldTemplate.objects.create(template_name='TEST 0269')
        for i, (key, old) in enumerate(M.KEYS.items()):
            FieldTemplateField.objects.create(
                template=tmpl, field_key=key, field_label='Religion', field_source='custom',
                field_type='text', section='Details', display_order=i,
                field_config=None if old is None else {'choices': old, 'card': 'x'})

    def _configs(self):
        # Only this test's fields: on CI the migrations have filled the table
        return {f.field_key: f.field_config for f in
                FieldTemplateField.objects.filter(template__template_name='TEST 0269')}

    def test_every_religion_field_gets_the_list(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        configs = self._configs()
        self.assertEqual(set(configs), set(M.KEYS))
        for key, cfg in configs.items():
            self.assertEqual(cfg['choices'], [
                'Hindu', 'Muslim', 'Christian', 'Sikh', 'Buddhist', 'Jain', 'Other'], key)
        self.assertEqual(configs['caw_victim_religion']['card'], 'x')

    def test_backwards_restores_earlier_choices(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        configs = self._configs()
        self.assertNotIn('choices', configs['complainant_religion'])
        self.assertEqual(configs['caw_victim_religion']['choices'], M.CAW_OLD)
