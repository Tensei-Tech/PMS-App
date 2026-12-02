import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField, OptionValue

MIG = importlib.import_module('apps.crimetab.migrations.0224_stolen_property_recovery_extent')


class StolenPropertyRecoveryExtentTests(TestCase):
    """0224: Recovered Value removed; Recovered Total / Partial added."""

    def setUp(self):
        for tmpl_name, (lst, sec, value_key, order, _ext) in MIG.PLANS.items():
            tmpl, _ = FieldTemplate.objects.get_or_create(template_name=tmpl_name)
            FieldTemplateField.objects.get_or_create(
                template=tmpl, field_key=value_key,
                defaults={'field_label': MIG.VALUE_LABEL, 'field_source': 'custom',
                          'field_type': 'number', 'is_required': False, 'section': sec,
                          'display_order': order, 'parent_field_key': lst,
                          'field_config': dict(MIG.VALUE_CONFIG)})
        MIG.forwards(django_apps, None)

    def _field(self, tmpl_name, key):
        return FieldTemplateField.objects.filter(
            template__template_name=tmpl_name, field_key=key).first()

    def test_value_removed_extent_added(self):
        self.assertEqual(
            list(OptionValue.objects.filter(option_group=MIG.EXTENT_GROUP)
                 .order_by('display_order').values_list('option_value', flat=True)),
            ['Total', 'Partial'])
        for tmpl_name, (lst, sec, value_key, order, ext) in MIG.PLANS.items():
            self.assertIsNone(self._field(tmpl_name, value_key))
            f = self._field(tmpl_name, ext)
            self.assertEqual((f.field_label, f.field_type, f.options_source, f.parent_field_key,
                              f.section, f.display_order, f.field_config, f.is_required),
                             ('Recovered', 'dropdown', MIG.EXTENT_OPTIONS, lst, sec, order,
                              {'part': 'recovery', 'extent': True}, False), tmpl_name)

    def test_backwards_and_forwards_again(self):
        MIG.backwards(django_apps, None)
        for tmpl_name, (_l, _s, value_key, _o, ext) in MIG.PLANS.items():
            self.assertIsNone(self._field(tmpl_name, ext))
            self.assertEqual(self._field(tmpl_name, value_key).field_config,
                             {'part': 'recovery', 'recovery_value': True})
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        for tmpl_name, (_l, _s, value_key, _o, ext) in MIG.PLANS.items():
            self.assertIsNone(self._field(tmpl_name, value_key))
            self.assertEqual(FieldTemplateField.objects.filter(
                template__template_name=tmpl_name, field_key=ext).count(), 1)
