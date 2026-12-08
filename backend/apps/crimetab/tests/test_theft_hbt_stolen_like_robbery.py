"""Migration 0270: Theft and HBT Stolen Property copied from Robbery / Dacoity."""
import importlib

from django.apps import apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField, OptionValue

M = importlib.import_module('apps.crimetab.migrations.0270_theft_hbt_stolen_like_robbery')

GROUPS = ['rd_stolen_props', 'theft_stolen_props', 'hbt_stolen_props']
ROBBERY_TYPES = ['Precious Metal / Jewellery', 'Cash', 'Vehicle', 'Other']


class TheftHbtStolenLikeRobberyTests(TestCase):
    def _field(self, tmpl, key, order, parent='', **extra):
        extra.setdefault('field_label', key)
        extra.setdefault('section', 'Stolen Property List')
        return FieldTemplateField.objects.create(
            template=tmpl, field_key=key, field_source='custom', display_order=order,
            parent_field_key=parent, **extra)

    def setUp(self):
        # On CI the migrations have filled the table: start these groups afresh
        FieldTemplateField.objects.filter(field_key__in=GROUPS).delete()
        FieldTemplateField.objects.filter(parent_field_key__in=GROUPS).delete()
        OptionValue.objects.filter(option_group__in=['robbery_property_types',
                                                     M.THEFT_TYPES_GROUP]).delete()
        for i, value in enumerate(ROBBERY_TYPES):
            OptionValue.objects.create(option_group='robbery_property_types',
                                       option_value=value, display_order=i)

        rd, _ = FieldTemplate.objects.get_or_create(template_name='TEST 0270 Robbery')
        self._field(rd, 'rd_stolen_props', 2010, field_type='repeating_group', field_config={
            'layout': 'by_type', 'name_field': 'rd_stolen_name',
            'type_field': 'rd_property_types', 'untyped_as': 'Other',
            'recovered_field': 'rd_recovered', 'recovery_section': 'Recovered Property'})
        p = 'rd_stolen_props'
        self._field(rd, 'rd_property_types', 2011, p, field_label='Type of Property',
                    field_type='dropdown', options_source='/api/options/robbery_property_types/')
        self._field(rd, 'rd_property_type_other', 2012, p, depends_on_field_key='rd_property_types',
                    depends_on_value='Other')
        self._field(rd, 'rd_stolen_name', 2013, p, field_label='1. Name of Property')
        self._field(rd, 'rd_stolen_description', 2015, p, field_type='textarea',
                    field_config={'show_for_types': ['Other']})
        self._field(rd, 'rd_cash_note_count', 2026, p, field_type='number')
        self._field(rd, 'rd_cash_total', 2027, p, field_type='number',
                    field_config={'product_of': ['rd_stolen_name', 'rd_cash_note_count']})
        self._field(rd, 'rd_recovered', 2040, p, field_type='checkbox')
        self._field(rd, 'rd_recovered_date', 2041, p, field_type='date')
        self._field(rd, 'rd_returned_to_owner', 2044, p, field_type='checkbox')

        theft, _ = FieldTemplate.objects.get_or_create(
            template_name='Property / Theft Extra Template')
        self.theft_group = self._field(theft, 'theft_stolen_props', 2002,
                                       field_type='repeating_group',
                                       section='Stolen Property Details',
                                       field_config={'untyped_as': 'Other Theft'})
        self.theft_types = self._field(theft, 'theft_types', 2003, 'theft_stolen_props',
                                       field_type='dropdown',
                                       options_source='/api/options/theft_types/')
        self._field(theft, 'theft_animal_breed', 2010, 'theft_stolen_props')
        self._field(theft, 'theft_exact_place', 2075, section=M.SPOT_SECTION)
        self._field(theft, 'theft_spot_photo_taken', 2078, section=M.SPOT_SECTION)

        hbt, _ = FieldTemplate.objects.get_or_create(template_name='HBT Extra Fields')
        self._field(hbt, 'hbt_stolen_props', 20, field_type='repeating_group')
        self._field(hbt, 'hbt_theft_types', 21, 'hbt_stolen_props', field_type='dropdown',
                    options_source='/api/options/hbt_theft_types/')
        self._field(hbt, 'hbt_recovered_datetime', 26, 'hbt_stolen_props', field_type='datetime')

    def _children(self, group):
        return {f.field_key: f for f in FieldTemplateField.objects.filter(parent_field_key=group)}

    def test_theft_and_hbt_get_robbery_fields(self):
        M.forwards(apps, None)
        M.forwards(apps, None)  # idempotent

        theft = self._children('theft_stolen_props')
        self.assertEqual(set(theft), {
            'theft_types', 'theft_type_other', 'theft_stolen_name', 'theft_stolen_description',
            'theft_cash_note_count', 'theft_cash_total', 'theft_recovered',
            'theft_recovered_date', 'theft_return_to_owner'})
        # The existing type field is kept (same row), now on Theft's own list
        self.assertEqual(theft['theft_types'].field_def_id, self.theft_types.field_def_id)
        self.assertEqual(theft['theft_types'].options_source,
                         '/api/options/theft_property_types/')
        self.assertEqual(theft['theft_types'].field_label, 'Type of Property')
        self.assertEqual(theft['theft_type_other'].depends_on_field_key, 'theft_types')
        self.assertEqual(theft['theft_stolen_name'].field_label, '1. Name of Property')
        self.assertEqual(theft['theft_cash_total'].field_config['product_of'],
                         ['theft_stolen_name', 'theft_cash_note_count'])
        self.assertEqual(theft['theft_stolen_description'].field_config['show_for_types'],
                         ['Other'] + M.THEFT_EXTRA_TYPES)
        # Order follows Robbery's, from Theft's own group; section stays Theft's
        self.assertEqual(theft['theft_cash_total'].display_order, 2002 + 17)
        self.assertEqual({f.section for f in theft.values()}, {'Stolen Property Details'})
        cfg = FieldTemplateField.objects.get(field_key='theft_stolen_props').field_config
        self.assertEqual(cfg, {
            'layout': 'by_type', 'name_field': 'theft_stolen_name', 'type_field': 'theft_types',
            'untyped_as': 'Other', 'recovered_field': 'theft_recovered',
            'recovery_section': 'Recovered Property'})
        self.assertEqual(
            list(OptionValue.objects.filter(option_group=M.THEFT_TYPES_GROUP)
                 .order_by('display_order').values_list('option_value', flat=True)),
            ['Precious Metal / Jewellery', 'Cash', 'Vehicle'] + M.THEFT_EXTRA_TYPES + ['Other'])

        self.assertFalse(FieldTemplateField.objects.filter(
            template__template_name=M.THEFT_TEMPLATE, section=M.SPOT_SECTION).exists())

        hbt = self._children('hbt_stolen_props')
        self.assertIn('hbt_type_other', hbt)
        self.assertIn('hbt_recovered_datetime', hbt)
        self.assertIn('hbt_recovered_return_to_owner', hbt)
        self.assertEqual(hbt['hbt_theft_types'].options_source,
                         '/api/options/robbery_property_types/')
        self.assertEqual(hbt['hbt_recovered_datetime'].field_type, 'date')
        self.assertEqual(hbt['hbt_cash_total'].display_order, 20 + 17)
        # Theft-only extra types are not added to HBT
        self.assertEqual(hbt['hbt_stolen_description'].field_config['show_for_types'], ['Other'])

    def test_backwards_restores_old_fields(self):
        M.forwards(apps, None)
        M.backwards(apps, None)
        theft = self._children('theft_stolen_props')
        self.assertEqual(theft['theft_stolen_name'].field_label, 'Name of Stolen Property')
        self.assertEqual(theft['theft_types'].options_source, '/api/options/theft_types/')
        self.assertEqual(set(theft) | set(self._children('hbt_stolen_props')),
                         {r['field_key'] for r in M.BEFORE if r['parent_field_key']})
        cfg = FieldTemplateField.objects.get(field_key='theft_stolen_props').field_config
        self.assertEqual(cfg.get('untyped_as'), 'Other Theft')
        self.assertFalse(OptionValue.objects.filter(option_group=M.THEFT_TYPES_GROUP).exists())
        spot = FieldTemplateField.objects.filter(template__template_name=M.THEFT_TEMPLATE,
                                                 section=M.SPOT_SECTION)
        self.assertEqual(set(spot.values_list('field_key', flat=True)),
                         {r['field_key'] for r in M.SPOT_BEFORE})
