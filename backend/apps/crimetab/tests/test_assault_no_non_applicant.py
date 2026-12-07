"""Migration 0270 (Assault): Assault on Public Servant loses the Non-Applicant Details tab."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import CaseCategory, CategoryFieldTemplate, FieldTemplate

M = importlib.import_module('apps.crimetab.migrations.0270_assault_no_non_applicant')


class AssaultNoNonApplicantTests(TestCase):
    def setUp(self):
        self.assault = CaseCategory.objects.filter(category_code='111').first() or \
            CaseCategory.objects.create(category_name=M.CATEGORY_NAME, category_code='111')
        self.other = CaseCategory.objects.create(category_name='TEST 0270 Other', category_code='T0270')
        self.tmpl, _ = FieldTemplate.objects.get_or_create(template_name=M.TEMPLATE_NAME)
        self.tmpl.fields.get_or_create(field_key='non_applicants', defaults={
            'field_label': 'Non-Applicants (maximum 3)', 'field_type': 'repeating_group'})
        for cat in (self.assault, self.other):
            CategoryFieldTemplate.objects.get_or_create(category=cat, template=self.tmpl)

    def _linked(self, cat):
        return CategoryFieldTemplate.objects.filter(category=cat, template=self.tmpl).exists()

    def test_tab_removed_from_assault_only(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        self.assertFalse(self._linked(self.assault))
        self.assertTrue(self._linked(self.other))
        # The template and its fields stay
        self.assertTrue(self.tmpl.fields.filter(field_key='non_applicants').exists())

    def test_backwards_links_it_again(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        self.assertTrue(self._linked(self.assault))
