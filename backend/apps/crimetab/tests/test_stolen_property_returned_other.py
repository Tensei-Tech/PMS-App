import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

MIG = importlib.import_module('apps.crimetab.migrations.0222_stolen_property_returned_other')


class StolenPropertyReturnedOtherTests(TestCase):
    """0222: Returned to Owner marked as a return field; Other (type) added."""

    def setUp(self):
        for tmpl_name, (lst, _sec, owner_key, _other, _order) in MIG.PLANS.items():
            tmpl, _ = FieldTemplate.objects.get_or_create(template_name=tmpl_name)
            FieldTemplateField.objects.get_or_create(
                template=tmpl, field_key=owner_key,
                defaults={'field_label': 'Returned to Owner', 'field_source': 'custom',
                          'field_type': 'checkbox', 'is_required': False,
                          'parent_field_key': lst, 'field_config': {'part': 'recovery'}})
        MIG.forwards(django_apps, None)

    def _field(self, tmpl_name, key):
        return FieldTemplateField.objects.filter(
            template__template_name=tmpl_name, field_key=key).first()

    def test_owner_marked_and_other_added(self):
        for tmpl_name, (lst, sec, owner_key, other_key, order) in MIG.PLANS.items():
            self.assertEqual(self._field(tmpl_name, owner_key).field_config,
                             {'part': 'recovery', 'return': True}, tmpl_name)
            o = self._field(tmpl_name, other_key)
            self.assertEqual((o.field_label, o.field_type, o.parent_field_key, o.section,
                              o.display_order, o.field_config, o.is_required),
                             ('Other (type)', 'text', lst, sec, order,
                              {'part': 'recovery', 'return': True}, False), tmpl_name)

    def test_backwards_and_forwards_again(self):
        MIG.backwards(django_apps, None)
        for tmpl_name, (_l, _s, owner_key, other_key, _o) in MIG.PLANS.items():
            self.assertIsNone(self._field(tmpl_name, other_key))
            self.assertEqual(self._field(tmpl_name, owner_key).field_config,
                             {'part': 'recovery'})
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        for tmpl_name, (_l, _s, _ow, other_key, _o) in MIG.PLANS.items():
            self.assertEqual(FieldTemplateField.objects.filter(
                template__template_name=tmpl_name, field_key=other_key).count(), 1)
