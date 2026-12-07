"""Migration 0274: Theft Investigation Details loses three yes / no questions."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

M = importlib.import_module('apps.crimetab.migrations.0274_theft_fewer_investigation_checks')


class TheftFewerInvestigationChecksTests(TestCase):
    def setUp(self):
        self.tmpl, _ = FieldTemplate.objects.get_or_create(template_name=M.TEMPLATE)
        keys = [r['field_key'] for r in M.REMOVED] + list(M.RENUMBERED)
        FieldTemplateField.objects.filter(template=self.tmpl, field_key__in=keys).delete()
        for row in M.REMOVED:
            FieldTemplateField.objects.create(template=self.tmpl, **row)
        for i, (key, (before, _)) in enumerate(M.RENUMBERED.items()):
            FieldTemplateField.objects.create(template=self.tmpl, field_key=key, field_label=before,
                                              field_type='radio', section=M.SECTION,
                                              display_order=2085 + i)

    def _labels(self):
        return dict(FieldTemplateField.objects.filter(template=self.tmpl, section=M.SECTION)
                    .values_list('field_key', 'field_label'))

    def test_three_removed_rest_renumbered(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        self.assertEqual(self._labels(), {
            'theft_toll_plaza_checked': '1. Toll Plaza Data Checked',
            'theft_fastag_checked': '2. FASTag Data Checked',
            'theft_anpr_checked': '3. ANPR Data Checked'})

    def test_backwards_puts_them_back(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        labels = self._labels()
        self.assertEqual(labels['theft_witness_examined'], '1. Witness Examined')
        self.assertEqual(labels['theft_bank_account_checked'], '3. Bank Account Checked')
        self.assertEqual(labels['theft_anpr_checked'], '6. ANPR Data Checked')
        row = FieldTemplateField.objects.get(template=self.tmpl, field_key='theft_social_media_checked')
        self.assertEqual((row.display_order, row.options_source), (2083, '/api/options/yes_no/'))
