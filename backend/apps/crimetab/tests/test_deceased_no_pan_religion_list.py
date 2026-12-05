"""Migration 0266: Deceased Person cards lose PAN and pick Religion from a list."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

M = importlib.import_module('apps.crimetab.migrations.0266_deceased_no_pan_religion_list')


class DeceasedNoPanReligionListTests(TestCase):
    def setUp(self):
        for template, card in M.CARDS.items():
            tmpl, _ = FieldTemplate.objects.get_or_create(template_name=template)
            FieldTemplateField.objects.filter(template=tmpl).delete()
            pan = dict(card['pan'])
            FieldTemplateField.objects.create(
                template=tmpl, field_key=pan.pop('field_key'), field_label='PAN',
                field_source='custom', field_type='text', section='Deceased Details',
                depends_on_value='Known', **pan)
            FieldTemplateField.objects.create(
                template=tmpl, field_key=card['religion'], field_label='Religion',
                field_source='custom', field_type='text', section='Deceased Details',
                display_order=1, field_config={'card': 'x'})
            FieldTemplateField.objects.create(
                template=tmpl, field_key=card['religion'].replace('deceased_religion',
                                                                  'unknown_physical_description'),
                field_label='Physical Description (Type)', field_source='custom',
                field_type='textarea', section='Deceased Details', display_order=2)

    def _keys(self):
        # Only this test's cards: on CI the migrations have filled the table
        return set(FieldTemplateField.objects.filter(template__template_name__in=M.CARDS)
                   .values_list('field_key', flat=True))

    def test_pan_removed_and_religion_is_a_list(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        self.assertEqual(self._keys(), {
            'case_deceased_religion', 'ad_deceased_religion',
            'case_unknown_physical_description', 'ad_unknown_physical_description'})
        self.assertEqual(
            set(FieldTemplateField.objects.filter(field_key__endswith='physical_description')
                .values_list('field_label', flat=True)), {'Physical Description'})
        for key in ('case_deceased_religion', 'ad_deceased_religion'):
            cfg = FieldTemplateField.objects.get(field_key=key).field_config
            self.assertEqual(cfg['choices'], [
                'Hindu', 'Muslim', 'Christian', 'Sikh', 'Buddhist', 'Jain', 'Other'])
            self.assertEqual(cfg['card'], 'x')

    def test_backwards_restores_pan_and_text_religion(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        pan = FieldTemplateField.objects.get(field_key='ad_deceased_pan')
        self.assertEqual((pan.display_order, pan.parent_field_key, pan.depends_on_value),
                         (119, 'ad_persons', 'Known'))
        self.assertIn('case_deceased_pan', self._keys())
        cfg = FieldTemplateField.objects.get(field_key='case_deceased_religion').field_config
        self.assertNotIn('choices', cfg)
        self.assertEqual(
            FieldTemplateField.objects.get(field_key='ad_unknown_physical_description').field_label,
            'Physical Description (Type)')
