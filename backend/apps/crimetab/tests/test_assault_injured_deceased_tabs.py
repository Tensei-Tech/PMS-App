"""Migration 0271: Assault on Public Servant gets Riot's four person tabs."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import CaseCategory, CategoryFieldTemplate, FieldTemplate
from apps.crimetab.services.dynamic_form_service import get_form_definition

M = importlib.import_module('apps.crimetab.migrations.0271_assault_injured_deceased_tabs')

SECTIONS = {'Injured Details': 'case_injured_persons', 'Deceased Details': 'case_deceased_persons',
            'Post Mortem': 'case_pm_tab', 'FSL / CA': 'case_fsl_ca_tab'}


class AssaultInjuredDeceasedTabsTests(TestCase):
    def setUp(self):
        self.assault = CaseCategory.objects.filter(category_code='111').first() or \
            CaseCategory.objects.create(category_name=M.CATEGORY_NAME, category_code='111')
        self.tmpl, _ = FieldTemplate.objects.get_or_create(template_name=M.TEMPLATE_NAME)
        for i, (section, key) in enumerate(SECTIONS.items()):
            self.tmpl.fields.get_or_create(field_key=key, defaults={
                'field_label': section, 'field_type': 'repeating_group', 'section': section,
                'display_order': 2010 + i})

    def _linked(self):
        return CategoryFieldTemplate.objects.filter(category=self.assault, template=self.tmpl).exists()

    def test_assault_shows_the_four_tabs(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        self.assertEqual(CategoryFieldTemplate.objects.filter(
            category=self.assault, template=self.tmpl).count(), 1)
        keys = {f['field_key'] for f in get_form_definition(self.assault.category_id)['fields']}
        self.assertTrue(set(SECTIONS.values()) <= keys)

    def test_backwards_unlinks(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        self.assertFalse(self._linked())
        self.assertTrue(self.tmpl.fields.exists())
