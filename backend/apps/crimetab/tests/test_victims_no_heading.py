"""Migration 0278: the Cheating Victims list has no heading."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

M = importlib.import_module('apps.crimetab.migrations.0278_victims_no_heading')
BEFORE = {'start_with_one_row': True, 'add_style': 'filled', 'one_line': True}


class VictimsNoHeadingTests(TestCase):
    def setUp(self):
        tmpl, _ = FieldTemplate.objects.get_or_create(template_name=M.TEMPLATE)
        FieldTemplateField.objects.filter(template=tmpl, field_key=M.GROUP).delete()
        self.group = FieldTemplateField.objects.create(
            template=tmpl, field_key=M.GROUP, field_label='Victims',
            field_type='repeating_group', field_source='custom', section='Victim Details',
            display_order=2110, field_config=dict(BEFORE))

    def _config(self):
        self.group.refresh_from_db()
        return self.group.field_config

    def test_heading_hidden_other_settings_kept(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        self.assertEqual(self._config(), {**BEFORE, 'hide_label': True})

    def test_backwards_shows_it_again(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        self.assertEqual(self._config(), BEFORE)
