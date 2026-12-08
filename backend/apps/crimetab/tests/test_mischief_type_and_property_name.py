"""Migration 0275: Mischief damaged property gets Type of Mischief and Property Name."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField, OptionValue

M = importlib.import_module('apps.crimetab.migrations.0275_mischief_type_and_property_name')


class MischiefTypeAndPropertyNameTests(TestCase):
    def setUp(self):
        self.tmpl, _ = FieldTemplate.objects.get_or_create(template_name=M.TEMPLATE)
        FieldTemplateField.objects.filter(template=self.tmpl).delete()
        OptionValue.objects.filter(option_group=M.OPTION_GROUP).delete()
        make = lambda key, label, ftype, order, parent='': FieldTemplateField.objects.create(  # noqa: E731
            template=self.tmpl, field_key=key, field_label=label, field_type=ftype,
            field_source='custom', section=M.SECTION, display_order=order, parent_field_key=parent)
        make(M.GROUP, 'Damage Property', 'repeating_group', 2010)
        make('mischief_property_description', 'Description', 'text', 2020, M.GROUP)
        make('mischief_property_value', 'Value (₹)', 'number', 2030, M.GROUP)
        make('mischief_total_value', 'Total Value (₹)', 'number', 2040)

    def _row(self):
        return [(f.field_key, f.field_label, f.field_type) for f in FieldTemplateField.objects
                .filter(template=self.tmpl, parent_field_key=M.GROUP).order_by('display_order')]

    def test_four_fields_in_order_on_one_line(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        self.assertEqual(self._row(), [
            ('mischief_type', '1. Type of Mischief', 'multi_select'),
            ('mischief_property_name', '2. Property Name', 'text'),
            ('mischief_property_description', '3. Description', 'text'),
            ('mischief_property_value', '4. Value (₹)', 'number')])
        group = FieldTemplateField.objects.get(template=self.tmpl, field_key=M.GROUP)
        self.assertEqual(group.field_config['card_columns'], 4)
        kind = FieldTemplateField.objects.get(template=self.tmpl, field_key='mischief_type')
        self.assertEqual(kind.field_config, {'picker': 'dropdown'})
        self.assertEqual(kind.options_source, '/api/options/mischief_types/')
        self.assertEqual(
            list(OptionValue.objects.filter(option_group=M.OPTION_GROUP)
                 .order_by('display_order').values_list('option_value', flat=True)), M.TYPES)

    def test_backwards(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        self.assertEqual(self._row(), [
            ('mischief_property_description', 'Description', 'text'),
            ('mischief_property_value', 'Value (₹)', 'number')])
        self.assertFalse(OptionValue.objects.filter(option_group=M.OPTION_GROUP).exists())
        group = FieldTemplateField.objects.get(template=self.tmpl, field_key=M.GROUP)
        self.assertNotIn('card_columns', group.field_config or {})
