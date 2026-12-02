import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models.dynamic_engine import FieldTemplate, FieldTemplateField
from apps.crimetab.models.groupings import CaseCategory, CaseCategoryGroup
from apps.crimetab.services.dynamic_form_service import get_form_definition

mig = importlib.import_module('apps.crimetab.migrations.0109_two_four_wheeler_theft_extra_fields')


class VehicleTheftExtraFieldsTests(TestCase):
    def setUp(self):
        group, _ = CaseCategoryGroup.objects.get_or_create(
            group_id=1, defaults={'group_name': '1 to 5', 'group_code': 'I TO V', 'display_order': 1}
        )
        self.vehicle = CaseCategory.objects.filter(category_code='STAND_VEHICLE').first() or \
            CaseCategory.objects.create(group=group, category_name='TEST Two/Four Wheeler Theft',
                                        category_code='STAND_VEHICLE', display_order=1)
        self.other = CaseCategory.objects.create(group=group, category_name='TEST Other',
                                                 category_code='TEST_OTHER', display_order=2)
        mig.forwards(django_apps, None)  # links the categories created above

    def _fields(self, category):
        return {f['field_key']: f for f in get_form_definition(category.pk)['fields']}

    def test_nine_fields_show_only_for_two_four_wheeler_theft(self):
        # Same end state whether or not the database already ran 0217, which
        # renamed the "D. Vehicle Theft" tab "Vehicle Theft"
        importlib.import_module(
            'apps.crimetab.migrations.0217_vehicle_theft_section_title').forwards(django_apps, None)
        fields = self._fields(self.vehicle)
        keys = [k for _, k, _, _, _ in mig.FIELDS]
        self.assertEqual(len(keys), 9)
        for key in keys:
            self.assertIn(key, fields)
            self.assertEqual(fields[key]['section'], 'Vehicle Theft')
            self.assertFalse(fields[key]['is_required'])
        self.assertFalse(any(k.startswith('vt_') for k in self._fields(self.other)))

    def test_sub_type_is_a_dropdown_of_vehicle_sub_types(self):
        f = self._fields(self.vehicle)['vt_vehicle_sub_type']
        self.assertEqual(f['field_type'], 'dropdown')
        self.assertEqual(f['options_source'], '/api/options/theft_vehicle_sub_types/')

    def test_idempotent_and_reversible(self):
        mig.forwards(django_apps, None)
        self.assertEqual(
            FieldTemplateField.objects.filter(template__template_name=mig.TEMPLATE_NAME).count(), 9)
        mig.backwards(django_apps, None)
        self.assertFalse(FieldTemplate.objects.filter(template_name=mig.TEMPLATE_NAME).exists())
        self.assertFalse(any(k.startswith('vt_') for k in self._fields(self.vehicle)))


class VehicleTheftSectionTitleTests(TestCase):
    """0217: the "D. Vehicle Theft" tab is called "Vehicle Theft"."""

    def setUp(self):
        self.mig = importlib.import_module('apps.crimetab.migrations.0217_vehicle_theft_section_title')
        mig.forwards(django_apps, None)
        self.mig.forwards(django_apps, None)

    def _sections(self):
        return set(FieldTemplateField.objects.filter(template__template_name=mig.TEMPLATE_NAME)
                   .values_list('section', flat=True))

    def test_renamed_and_back(self):
        self.assertEqual(self._sections(), {'Vehicle Theft'})
        self.mig.forwards(django_apps, None)   # idempotent
        self.assertEqual(self._sections(), {'Vehicle Theft'})
        self.mig.backwards(django_apps, None)
        self.assertEqual(self._sections(), {'D. Vehicle Theft'})


class VehicleTheftLabelsUnnumberedTests(TestCase):
    """0218: no "1. " .. "9. " before the Vehicle Theft labels."""

    def setUp(self):
        self.mig = importlib.import_module('apps.crimetab.migrations.0218_vehicle_theft_labels_unnumbered')
        mig.forwards(django_apps, None)
        self.mig.forwards(django_apps, None)

    def _labels(self):
        return dict(FieldTemplateField.objects.filter(template__template_name=mig.TEMPLATE_NAME)
                    .values_list('field_key', 'field_label'))

    def test_unnumbered_and_back(self):
        labels = self._labels()
        self.assertEqual(labels['vt_vehicle_number'], 'Vehicle Number')
        self.assertEqual(labels['vt_engine_number'], 'Engine Number (optional)')
        self.assertFalse(any(l[0].isdigit() for l in labels.values()))
        self.mig.forwards(django_apps, None)   # idempotent
        self.assertEqual(self._labels(), labels)
        self.mig.backwards(django_apps, None)
        self.assertEqual(self._labels()['vt_rc_number'], '7. Registration Certificate (RC) Number')
