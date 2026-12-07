"""Migration 0267: Post Mortem fields on one line, shorter "Other" labels."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

M = importlib.import_module('apps.crimetab.migrations.0267_post_mortem_one_line')


class PostMortemOneLineTests(TestCase):
    def setUp(self):
        tmpl = FieldTemplate.objects.create(template_name='TEST 0267')
        for key in M.VIEWS:
            FieldTemplateField.objects.create(
                template=tmpl, field_key=key, field_label='Post Mortem', field_source='custom',
                field_type='repeating_group', section='Post Mortem',
                field_config={'layout': 'part_of', 'part': 'Post Mortem'})
        for key, (old, _) in M.LABELS.items():
            FieldTemplateField.objects.create(
                template=tmpl, field_key=key, field_label=old, field_source='custom',
                field_type='text', section='Deceased Details')

    def _labels(self):
        return dict(FieldTemplateField.objects.filter(field_key__in=M.LABELS)
                    .values_list('field_key', 'field_label'))

    def test_six_per_line_and_short_labels(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent
        for view in FieldTemplateField.objects.filter(field_key__in=M.VIEWS):
            self.assertEqual(view.field_config['card_columns'], 6)
            self.assertEqual(view.field_config['layout'], 'part_of')
        self.assertEqual(self._labels(), {
            'case_cause_of_death_other': 'Other Cause',
            'ad_cause_of_death_other': 'Other Cause',
            'case_preserve_other': 'Other Preserve',
            'ad_preserve_other': 'Other Preserve',
        })

    def test_backwards(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        for view in FieldTemplateField.objects.filter(field_key__in=M.VIEWS):
            self.assertNotIn('card_columns', view.field_config)
        self.assertEqual(self._labels()['ad_preserve_other'], 'Other Preserve (type)')
