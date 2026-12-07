"""Migration 0272: Assault on Public Servant loses the old Injured Person Details tab; Hurt keeps it."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import CaseCategory, CategoryFieldTemplate, FieldTemplate

M = importlib.import_module('apps.crimetab.migrations.0272_assault_no_hurt_injured')


class AssaultNoHurtInjuredTests(TestCase):
    def setUp(self):
        self.assault = CaseCategory.objects.filter(category_code='111').first() or \
            CaseCategory.objects.create(category_name=M.CATEGORY_NAME, category_code='111')
        self.hurt = CaseCategory.objects.filter(category_code='121').first() or \
            CaseCategory.objects.create(category_name='Hurt', category_code='121')
        self.tmpl, _ = FieldTemplate.objects.get_or_create(template_name=M.TEMPLATE_NAME)
        self.tmpl.fields.get_or_create(field_key='hurt_injured_persons', defaults={
            'field_label': 'Injured Persons', 'field_type': 'repeating_group'})
        for cat in (self.assault, self.hurt):
            CategoryFieldTemplate.objects.get_or_create(category=cat, template=self.tmpl)

    def _linked(self, cat):
        return CategoryFieldTemplate.objects.filter(category=cat, template=self.tmpl).exists()

    def test_removed_from_assault_only(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        self.assertFalse(self._linked(self.assault))
        self.assertTrue(self._linked(self.hurt))
        self.assertTrue(self.tmpl.fields.filter(field_key='hurt_injured_persons').exists())

    def test_backwards_links_it_again(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        self.assertTrue(self._linked(self.assault))
