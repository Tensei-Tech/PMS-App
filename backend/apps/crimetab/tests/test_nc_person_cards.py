import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

MIG = importlib.import_module('apps.crimetab.migrations.0256_nc_person_cards')


class NcPersonCardTests(TestCase):
    """0256: N.C. Complainant and Non Applicant as three-per-line person cards."""

    def setUp(self):
        # Start from this test's own rows (update_or_create: on a migrated
        # database the real ones already exist)
        tmpl, _ = FieldTemplate.objects.get_or_create(template_name=MIG.TEMPLATE)

        def row(key, ftype, order=0, parent=None):
            FieldTemplateField.objects.update_or_create(
                template=tmpl, field_key=key,
                defaults={'field_label': key, 'field_source': 'custom',
                          'field_type': ftype, 'is_required': False,
                          'display_order': order, 'parent_field_key': parent,
                          'field_config': {'x': 1}})

        for lst in MIG.CARD_LISTS:
            row(lst, 'repeating_group')
        for lst, (address, aadhaar, address_order, aadhaar_order) in MIG.PERSON_FIELDS.items():
            row(address, 'textarea', address_order, lst)
            row(aadhaar, 'text', aadhaar_order, lst)
        # Another template's list is left alone
        other, _ = FieldTemplate.objects.get_or_create(template_name='TEST Other Template')
        FieldTemplateField.objects.update_or_create(
            template=other, field_key='nc_complainants',
            defaults={'field_label': 'Other', 'field_source': 'custom',
                      'field_type': 'repeating_group', 'is_required': False,
                      'field_config': {}})

    def _f(self, key, tmpl=MIG.TEMPLATE):
        return FieldTemplateField.objects.get(template__template_name=tmpl, field_key=key)

    def test_three_per_line_address_last_and_back(self):
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        for key in MIG.CARD_LISTS:
            self.assertEqual(self._f(key).field_config, {'x': 1, 'card_columns': 3}, key)
        for address, aadhaar, _a, _b in MIG.PERSON_FIELDS.values():
            # Address takes two columns and ends the card, after Aadhaar
            self.assertEqual(self._f(address).field_config, {'x': 1, 'card_span': 2})
            self.assertGreater(self._f(address).display_order,
                               self._f(aadhaar).display_order, address)
            self.assertEqual(self._f(aadhaar).field_config, {'x': 1})
        self.assertEqual(self._f('nc_complainants', 'TEST Other Template').field_config, {})

        MIG.backwards(django_apps, None)
        for key in MIG.CARD_LISTS:
            self.assertEqual(self._f(key).field_config, {'x': 1}, key)
        for address, aadhaar, address_order, aadhaar_order in MIG.PERSON_FIELDS.values():
            self.assertEqual(self._f(address).field_config, {'x': 1})
            self.assertEqual((self._f(address).display_order, self._f(aadhaar).display_order),
                             (address_order, aadhaar_order))


NA = importlib.import_module('apps.crimetab.migrations.0257_nc_non_applicant_open_four_per_line')


class NcNonApplicantOpenFourPerLineTests(TestCase):
    """0257: Non Applicant opens with one card, four fields per line."""

    def setUp(self):
        NcPersonCardTests.setUp(self)
        MIG.forwards(django_apps, None)   # 0256 first, as on the database

    def _f(self, key):
        return FieldTemplateField.objects.get(
            template__template_name=NA.TEMPLATE, field_key=key)

    def test_open_four_per_line_and_back(self):
        NA.forwards(django_apps, None)
        NA.forwards(django_apps, None)   # idempotent
        self.assertEqual(self._f(NA.LIST).field_config,
                         {'x': 1, 'card_columns': 4, 'start_with_one_row': True})
        self.assertEqual(self._f(NA.ADDRESS).field_config, {'x': 1, 'card_span': 1})
        # Complainant keeps 0256's three per line, closed until Add
        self.assertEqual(self._f('nc_complainants').field_config,
                         {'x': 1, 'card_columns': 3})
        self.assertEqual(self._f('nc_cmp_address').field_config, {'x': 1, 'card_span': 2})

        NA.backwards(django_apps, None)
        self.assertEqual(self._f(NA.LIST).field_config, {'x': 1, 'card_columns': 3})
        self.assertEqual(self._f(NA.ADDRESS).field_config, {'x': 1, 'card_span': 2})
