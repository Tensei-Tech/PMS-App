import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

MIG = importlib.import_module('apps.crimetab.migrations.0227_stolen_property_animal_picker')
LABELS = {'Precious Metal / Jewellery': 'Name of Property / Ornaments'}


class StolenPropertyAnimalPickerTests(TestCase):
    """0227: the name box is an animal picker on cattle items."""

    def setUp(self):
        for tmpl_name, (key, _cattle) in MIG.PLANS.items():
            tmpl, _ = FieldTemplate.objects.get_or_create(template_name=tmpl_name)
            # update_or_create: on a migrated database the real row already
            # exists; the test starts from its own config
            FieldTemplateField.objects.update_or_create(
                template=tmpl, field_key=key,
                defaults={'field_label': 'Name of Property', 'field_source': 'custom',
                          'field_type': 'text', 'is_required': False,
                          'field_config': {'type_labels': dict(LABELS)}})

    def _cfg(self, tmpl_name, key):
        return FieldTemplateField.objects.get(
            template__template_name=tmpl_name, field_key=key).field_config

    def test_forwards_backwards(self):
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        for tmpl_name, (key, cattle) in MIG.PLANS.items():
            cfg = self._cfg(tmpl_name, key)
            self.assertEqual(cfg['type_labels'], LABELS)
            picker = cfg['type_pickers'][cattle]
            self.assertTrue(picker['other'])
            self.assertEqual(picker['choices'][0],
                             ['Buffalo', ['He-buffalo', 'She-buffalo', 'Buffalo calf']])
            self.assertEqual(len(picker['choices']), 9)
        MIG.backwards(django_apps, None)
        for tmpl_name, (key, _cattle) in MIG.PLANS.items():
            self.assertEqual(self._cfg(tmpl_name, key), {'type_labels': LABELS})


WORDS = importlib.import_module('apps.crimetab.migrations.0236_stolen_property_animal_words')


class StolenPropertyAnimalWordsTests(TestCase):
    """0236: plain male / female / young words; Duck no longer listed."""

    def setUp(self):
        StolenPropertyAnimalPickerTests.setUp(self)
        MIG.forwards(django_apps, None)

    def _picker(self, tmpl_name, key, cattle):
        return FieldTemplateField.objects.get(
            template__template_name=tmpl_name, field_key=key).field_config['type_pickers'][cattle]

    def test_forwards_backwards(self):
        WORDS.forwards(django_apps, None)
        WORDS.forwards(django_apps, None)   # idempotent
        for tmpl_name, (key, cattle) in MIG.PLANS.items():
            picker = self._picker(tmpl_name, key, cattle)
            self.assertTrue(picker['other'])
            self.assertEqual(len(picker['choices']), 8)
            self.assertEqual(picker['choices'][0],
                             ['Buffalo', ['Bull Buffalo', 'Cow Buffalo', 'Buffalo Calf']])
            self.assertEqual(picker['choices'][-1], ['Chicken', ['Cock', 'Hen', 'Chick']])
            self.assertNotIn('Duck', [a for a, _ in picker['choices']])
        WORDS.backwards(django_apps, None)
        for tmpl_name, (key, cattle) in MIG.PLANS.items():
            self.assertEqual(self._picker(tmpl_name, key, cattle)['choices'], MIG.ANIMALS)
