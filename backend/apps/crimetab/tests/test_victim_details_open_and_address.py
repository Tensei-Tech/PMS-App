"""Migration 0277: Victim Details opens on Victim #1, no count box, Address added;
the Type of Cheating labels lose their numbers."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

M = importlib.import_module('apps.crimetab.migrations.0277_victim_details_open_and_address')


class VictimDetailsOpenAndAddressTests(TestCase):
    def setUp(self):
        self.tmpl, _ = FieldTemplate.objects.get_or_create(template_name=M.TEMPLATE)
        FieldTemplateField.objects.filter(template=self.tmpl).delete()
        FieldTemplateField.objects.create(template=self.tmpl, field_key='cheating_victim_count',
                                          **M.COUNT)
        FieldTemplateField.objects.create(
            template=self.tmpl, field_key=M.GROUP, field_label='Victims',
            field_type='repeating_group', field_source='custom', section=M.SECTION,
            display_order=2110)
        for order, (key, child) in enumerate(
                [('cheating_victim_name', 'Name'), ('cheating_victim_age', 'Age'),
                 ('cheating_victim_gender', 'Gender')], start=2111):
            FieldTemplateField.objects.create(
                template=self.tmpl, field_key=key, field_label=child, field_type='text',
                field_source='custom', section=M.SECTION, display_order=order,
                parent_field_key=M.GROUP)
        for key, (old, _) in M.LABELS.items():
            FieldTemplateField.objects.create(
                template=self.tmpl, field_key=key, field_label=old, field_type='text',
                field_source='custom', section='Type of Cheating', display_order=2000)

    def _victims(self):
        return [(f.field_key, f.field_label, f.parent_field_key) for f in
                FieldTemplateField.objects.filter(template=self.tmpl, section=M.SECTION)
                .order_by('display_order')]

    def _label(self, key):
        return FieldTemplateField.objects.get(template=self.tmpl, field_key=key).field_label

    def test_no_count_first_victim_open_and_address(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        self.assertEqual(self._victims(), [
            (M.GROUP, 'Victims', None),
            ('cheating_victim_name', 'Name', M.GROUP),
            ('cheating_victim_age', 'Age', M.GROUP),
            ('cheating_victim_gender', 'Gender', M.GROUP),
            ('cheating_victim_address', 'Address', M.GROUP)])
        group = FieldTemplateField.objects.get(template=self.tmpl, field_key=M.GROUP)
        self.assertEqual(group.field_config, {'start_with_one_row': True, 'add_style': 'filled',
                                             'one_line': True})
        self.assertEqual(self._label('cheating_mode'), 'Mode of Cheating')
        self.assertEqual(self._label('cheating_fraud_nature'), 'Nature of Fraud')
        self.assertEqual(self._label('cheating_total_value'), 'Total Value (₹)')

    def test_backwards_puts_it_back(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        keys = [k for k, *_ in self._victims()]
        self.assertEqual(keys, ['cheating_victim_count', M.GROUP, 'cheating_victim_name',
                                'cheating_victim_age', 'cheating_victim_gender'])
        count = FieldTemplateField.objects.get(template=self.tmpl, field_key='cheating_victim_count')
        self.assertEqual(count.options_source, 'stepper')
        self.assertIsNone(FieldTemplateField.objects.get(template=self.tmpl, field_key=M.GROUP)
                          .field_config)
        self.assertEqual(self._label('cheating_mode'), '1. Mode of Cheating')
