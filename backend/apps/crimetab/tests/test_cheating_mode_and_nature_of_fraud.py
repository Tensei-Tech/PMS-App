"""Migration 0276: Type of Cheating gets Mode of Cheating and Nature of Fraud dropdowns."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField, OptionValue

M = importlib.import_module('apps.crimetab.migrations.0276_cheating_mode_and_nature_of_fraud')


class CheatingModeAndNatureOfFraudTests(TestCase):
    def setUp(self):
        self.tmpl, _ = FieldTemplate.objects.get_or_create(template_name=M.TEMPLATE)
        FieldTemplateField.objects.filter(template=self.tmpl, section=M.SECTION).delete()
        OptionValue.objects.filter(option_group__in=M.OPTION_GROUPS).delete()
        for row in M.REMOVED:
            FieldTemplateField.objects.create(template=self.tmpl, **row)
        label, order, source = M.OLD_TOTAL
        FieldTemplateField.objects.create(
            template=self.tmpl, field_key=M.TOTAL, field_label=label, field_type='number',
            field_source='custom', section=M.SECTION, display_order=order, options_source=source)

    def _section(self):
        return [(f.field_key, f.field_label, f.field_type, f.options_source) for f in
                FieldTemplateField.objects.filter(template=self.tmpl, section=M.SECTION)
                .order_by('display_order')]

    def test_two_dropdowns_and_a_typed_total(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        self.assertEqual(self._section(), [
            ('cheating_mode', '1. Mode of Cheating', 'multi_select', '/api/options/cheating_modes/'),
            ('cheating_fraud_nature', '2. Nature of Fraud', 'multi_select',
             '/api/options/fraud_natures/'),
            ('cheating_total_value', '3. Total Value (₹)', 'number', None)])
        for key in ('cheating_mode', 'cheating_fraud_nature'):
            self.assertEqual(FieldTemplateField.objects.get(template=self.tmpl, field_key=key)
                             .field_config, {'picker': 'dropdown'})
        for group, values in M.OPTION_GROUPS.items():
            self.assertEqual(list(OptionValue.objects.filter(option_group=group)
                                  .order_by('display_order')
                                  .values_list('option_value', flat=True)), values)
            self.assertEqual(values[-1], 'Other')

    def test_backwards_puts_the_old_fields_back(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        keys = [k for k, *_ in self._section()]
        self.assertEqual(keys, [r['field_key'] for r in M.REMOVED] + [M.TOTAL])
        total = FieldTemplateField.objects.get(template=self.tmpl, field_key=M.TOTAL)
        self.assertEqual((total.field_label, total.options_source), (M.OLD_TOTAL[0], M.OLD_TOTAL[2]))
        amount = FieldTemplateField.objects.get(template=self.tmpl, field_key='cheating_cash_amount')
        self.assertEqual((amount.depends_on_field_key, amount.depends_on_value), ('cheating_cash', 'Yes'))
        self.assertFalse(OptionValue.objects.filter(option_group__in=M.OPTION_GROUPS).exists())
