"""Migration 0268: the PM Report tick is named "PM Report Received"."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

M = importlib.import_module('apps.crimetab.migrations.0268_pm_report_received')


class PmReportReceivedTests(TestCase):
    def setUp(self):
        tmpl = FieldTemplate.objects.create(template_name='TEST 0268')
        for key in M.KEYS:
            FieldTemplateField.objects.create(
                template=tmpl, field_key=key, field_label='PM Report', field_source='custom',
                field_type='checkbox', section='Post Mortem')

    def _labels(self):
        return set(FieldTemplateField.objects.filter(field_key__in=M.KEYS)
                   .values_list('field_label', flat=True))

    def test_renamed(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        self.assertEqual(self._labels(), {'PM Report Received'})

    def test_backwards(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        self.assertEqual(self._labels(), {'PM Report'})
