from django.test import TestCase

from apps.cases.models import CaseRecord
from apps.core.tenancy import TenantContext
from apps.crimetab.models import (
    CaseCategory,
    CaseExtraFieldValue,
    CategoryFieldTemplate,
    FieldTemplate,
    OptionValue,
)
from apps.crimetab.services.dynamic_form_service import get_form_definition
from apps.crimetab.services.table_field_values import table_values_for_case
from apps.crimetab.views import _save_case_child_entities

TEMPLATE = 'Robbery / Dacoity Extra Fields'


class RobberyDacoityExtraFieldTests(TestCase):
    """Robbery and Dacoity extra fields come from one database template; answers are rows in case_extra_field_values."""

    def setUp(self):
        self.robbery = CaseCategory.objects.filter(category_code='104').first() or \
            CaseCategory.objects.create(category_name='Robbery', category_code='104')
        self.dacoity = CaseCategory.objects.filter(category_code='103').first() or \
            CaseCategory.objects.create(category_name='Dacoity', category_code='103')
        self.tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE).first()
        if not self.tmpl:
            import importlib
            mig = importlib.import_module('apps.crimetab.migrations.0143_robbery_dacoity_extra_fields')
            from django.apps import apps as django_apps
            mig.forwards(django_apps, None)
            self.tmpl = FieldTemplate.objects.get(template_name=TEMPLATE)
        # Stolen items one line per type (0203); it is idempotent
        import importlib
        from django.apps import apps as django_apps
        importlib.import_module(
            'apps.crimetab.migrations.0203_stolen_property_one_line_per_type').forwards(django_apps, None)
        # 0265 later hid these cards on the tab; they are checked as they were
        importlib.import_module(
            'apps.crimetab.migrations.0265_person_cards_from_ad').backwards(django_apps, None)
        # Nothing is required (0204)
        importlib.import_module(
            'apps.crimetab.migrations.0204_robbery_dacoity_fields_optional').forwards(django_apps, None)
        # Metal is one dropdown (0205)
        importlib.import_module(
            'apps.crimetab.migrations.0205_stolen_property_metal_dropdown').forwards(django_apps, None)
        # Recovered Property recorded on the stolen items (0206)
        importlib.import_module(
            'apps.crimetab.migrations.0206_recovered_property_from_stolen_items').forwards(django_apps, None)
        # ... shown under its own heading (0207)
        importlib.import_module(
            'apps.crimetab.migrations.0207_recovered_property_own_section').forwards(django_apps, None)
        # Injured / Deceased person cards: ticks with one Date & Time box each
        # (0208 - 0210), no deceased Aadhaar / PAN (0211), one-column address
        # (0212), no injured PAN (0213)
        for name in ('0208_robbery_person_cards', '0209_robbery_postmortem_checkbox',
                     '0210_robbery_person_ticks_with_dates',
                     '0211_robbery_deceased_no_aadhaar_pan',
                     '0212_robbery_deceased_address_one_column',
                     '0213_robbery_injured_no_pan'):
            importlib.import_module(f'apps.crimetab.migrations.{name}').forwards(django_apps, None)
        # No "Name of Ornament": the name box reads "Name of Property /
        # Ornaments" on Precious Metal lines (0221)
        importlib.import_module(
            'apps.crimetab.migrations.0221_stolen_property_precious_metal_name').forwards(django_apps, None)
        # Vehicle line asks only Type of Vehicle (0228)
        importlib.import_module(
            'apps.crimetab.migrations.0228_robbery_vehicle_type_only').forwards(django_apps, None)
        # ... whose name box reads "Vehicle Name" (0229)
        importlib.import_module(
            'apps.crimetab.migrations.0229_robbery_vehicle_name_label').forwards(django_apps, None)
        # ... and its details are back, in one "Detail" box (0230)
        importlib.import_module(
            'apps.crimetab.migrations.0230_robbery_vehicle_detail_panel').forwards(django_apps, None)
        # Mobile and Electronic items pick their name from a list (0231)
        importlib.import_module(
            'apps.crimetab.migrations.0231_robbery_electronic_item_picker').forwards(django_apps, None)
        # Metal Wire / Cable items: "Name of Metal Wire", picked from a list (0232)
        importlib.import_module(
            'apps.crimetab.migrations.0232_robbery_metal_wire_picker').forwards(django_apps, None)
        # Type of Vehicle: Other Vehicle opens a box to type (0233)
        importlib.import_module(
            'apps.crimetab.migrations.0233_robbery_vehicle_type_other_typed').forwards(django_apps, None)
        # ... and the electronics list is five items (0234)
        importlib.import_module(
            'apps.crimetab.migrations.0234_robbery_electronic_five_items').forwards(django_apps, None)
        # House / Building Materials items pick their name from a list (0235)
        importlib.import_module(
            'apps.crimetab.migrations.0235_robbery_building_material_picker').forwards(django_apps, None)
        # Religious / Antique Property items pick their name from a list (0237)
        importlib.import_module(
            'apps.crimetab.migrations.0237_robbery_religious_item_picker').forwards(django_apps, None)
        # Diamond and Precious Stone: "Diamond and Stone", no Metal box (0238)
        importlib.import_module(
            'apps.crimetab.migrations.0238_robbery_diamond_no_metal').forwards(django_apps, None)
        # Agricultural Produce: "Agricultural Product", picked from a list (0239)
        importlib.import_module(
            'apps.crimetab.migrations.0239_robbery_agricultural_picker').forwards(django_apps, None)
        # ... and the diamond name box reads "Diamond and Stone Name" (0240)
        importlib.import_module(
            'apps.crimetab.migrations.0240_robbery_diamond_name_label').forwards(django_apps, None)
        # ... and picks the stone from a list (0241)
        importlib.import_module(
            'apps.crimetab.migrations.0241_robbery_diamond_stone_picker').forwards(django_apps, None)
        # ... with a Description box before its value (0242)
        importlib.import_module(
            'apps.crimetab.migrations.0242_robbery_diamond_description').forwards(django_apps, None)
        # Electronics list without Earbuds (0243)
        importlib.import_module(
            'apps.crimetab.migrations.0243_robbery_electronic_no_earbuds').forwards(django_apps, None)
        # Cash items: the name box reads "Cash" (0244)
        importlib.import_module(
            'apps.crimetab.migrations.0244_robbery_cash_name_label').forwards(django_apps, None)
        # ... and its total box reads "Total" (0245)
        importlib.import_module(
            'apps.crimetab.migrations.0245_robbery_cash_total_label').forwards(django_apps, None)
        # ... after Count of Notes (0246)
        importlib.import_module(
            'apps.crimetab.migrations.0246_robbery_cash_notes_before_total').forwards(django_apps, None)
        # ... and the Cash box picks its note from a small list (0247)
        importlib.import_module(
            'apps.crimetab.migrations.0247_robbery_cash_note_picker').forwards(django_apps, None)
        # ... and Total fills in as note value x count (0248)
        importlib.import_module(
            'apps.crimetab.migrations.0248_robbery_cash_total_auto').forwards(django_apps, None)
        # ATM and Banking Related lines look like Cash lines (0249)
        importlib.import_module(
            'apps.crimetab.migrations.0249_robbery_atm_like_cash').forwards(django_apps, None)
        for cat in (self.robbery, self.dacoity):
            CategoryFieldTemplate.objects.get_or_create(category=cat, template=self.tmpl)

    def _case(self, cid, sub_category):
        return CaseRecord.objects.create(
            id=cid, case_number=f'CR/{cid}', title=f'TEST {sub_category.upper()}', sub_category=sub_category,
            module_key='form_1_5', station_name='TEST Station', extra_fields={}
        )

    def _payload(self):
        values = {
            # One line per stolen item: its type and that type's fields
            'rd_stolen_props': [
                {'rd_property_types': 'Precious Metal / Jewellery', 'rd_stolen_name': 'Gold Chain',
                 'rd_ornament_metal': 'Gold',
                 'rd_ornament_value': '120000'},
                {'rd_property_types': 'Precious Metal / Jewellery', 'rd_stolen_name': 'Anklet',
                 'rd_ornament_metal': 'Other',
                 'rd_ornament_metal_other': 'White Gold', 'rd_ornament_value': '30000'},
                {'rd_property_types': 'Vehicle', 'rd_stolen_name': 'Motorcycle',
                 'rd_vehicle_type': 'Two Wheeler (Motorcycle / Scooter / Moped)',
                 'rd_vehicle_engine_number': 'ENG123', 'rd_vehicle_photo': True,
                 'rd_stolen_value': '65000',
                 # Recovered Property is recorded on the item (0206)
                 'rd_recovered': True, 'rd_recovered_from': 'Accused no. 1',
                 'rd_recovered_value': '65000', 'rd_returned_to_owner': True},
                {'rd_property_types': 'Cash', 'rd_stolen_name': 'Cash',
                 'rd_cash_total': '₹50,000', 'rd_cash_note_count': '500 × 100 notes'},
            ],
            'rd_injured_persons': [
                {'rd_injured_name': 'Ramesh Patil', 'rd_injured_age': '45', 'rd_injured_gender': 'Male',
                 'rd_injured_died': 'Yes', 'rd_injured_death_datetime': '28/10/2026 22:15',
                 'rd_injured_inquest': 'Yes', 'rd_injured_inquest_datetime': '29/10/2026 09:00',
                 'rd_injured_exhumation': 'No'},
                {'rd_injured_name': 'Suman Patil', 'rd_injured_age': '40', 'rd_injured_gender': 'Female',
                 'rd_injured_died': 'No'},
            ],
            'rd_deceased_persons': [
                {'rd_deceased_name': 'Ramesh Patil', 'rd_deceased_occupation': 'Shopkeeper',
                 'rd_deceased_address': 'Main Road, Wardha', 'rd_postmortem': 'Yes',
                 'rd_postmortem_date': '29/10/2026 11:30',
                 'rd_viscera_fsl': 'Yes', 'rd_viscera_fsl_date': '30/10/2026 10:00',
                 'rd_fsl_report': 'No'},
            ],
        }
        return {**values, 'extra_fields': {**values, 'keep_me': 'yes', 'extra_field_values': dict(values)}}

    def test_form_definition_has_fields_for_robbery_and_dacoity(self):
        for cat in (self.robbery, self.dacoity):
            fields = {f['field_key']: f for f in get_form_definition(cat.category_id)['fields']}
            for key in ('rd_stolen_props', 'rd_property_types', 'rd_ornament_metal',
                        'rd_vehicle_type', 'rd_cash_total', 'rd_recovered',
                        'rd_injured_persons', 'rd_injured_death_datetime', 'rd_deceased_persons',
                        'rd_postmortem_date', 'rd_fsl_report_date'):
                self.assertIn(key, fields, f'{cat.category_name}: missing {key}')
            # Gone: Name of Ornament (0221) and the separate time boxes (0210)
            for key in ('rd_ornament_name', 'rd_postmortem_time', 'rd_fsl_report_time'):
                self.assertNotIn(key, fields, f'{cat.category_name}: still has {key}')
            # Vehicle details are filled in one "Detail" box, after the value (0230)
            value = fields['rd_stolen_value']
            for key in ('rd_vehicle_engine_number', 'rd_vehicle_chassis_number',
                        'rd_vehicle_reg_number', 'rd_vehicle_unique_mark',
                        'rd_vehicle_photo', 'rd_vehicle_ownership_doc'):
                f = fields[key]
                self.assertEqual((f.get('field_config') or {}).get('panel'), 'Detail', key)
                self.assertEqual((f['parent_field_key'], f['depends_on_value']),
                                 ('rd_stolen_props', 'Vehicle'), key)
                self.assertGreater(f['display_order'], value['display_order'], key)
            self.assertEqual(fields['rd_vehicle_photo']['field_type'], 'checkbox')
            self.assertEqual(
                (value.get('field_config') or {}).get('type_labels', {}).get('Vehicle'), 'Value (₹)')
            picker = (fields['rd_stolen_name'].get('field_config') or {}).get(
                'type_pickers', {}).get('Mobile and Electronic Instrument')
            self.assertEqual(picker['choices'],
                             ['Smartphone', 'TV', 'Laptops', 'Smartwatches'])
            self.assertTrue(picker['other'])
            self.assertEqual(picker['other_label'], 'Other (type)')
            name_cfg = fields['rd_stolen_name'].get('field_config') or {}
            wire = name_cfg.get('type_pickers', {}).get('Metal Wire / Cable')
            self.assertEqual(wire['choices'], ['Copper wire', 'Aluminum wire',
                                               'Galvanized Iron (GI) wire', 'Steel wire',
                                               'Brass wire'])
            self.assertEqual(wire['other_label'], 'Other (type)')
            building = name_cfg.get('type_pickers', {}).get('House / Building Materials')
            self.assertEqual(building['choices'], ['Sand', 'Bricks', 'Cement', 'Tiles', 'Iron bar'])
            self.assertEqual(building['other_label'], 'Other (type)')
            religious = name_cfg.get('type_pickers', {}).get('Religious / Antique Property')
            self.assertEqual(religious['choices'], ['Donation box', 'Statue'])
            self.assertEqual(religious['other_label'], 'Other (type)')
            self.assertEqual(name_cfg.get('type_labels', {}).get('Diamond and Precious Stone'),
                             'Diamond and Stone Name')
            self.assertEqual(name_cfg.get('type_labels', {}).get('Cash'), 'Cash')
            cash = name_cfg.get('type_pickers', {}).get('Cash')
            self.assertEqual(cash['choices'][0], '₹5')
            self.assertEqual(cash['choices'][-1], '₹2000')
            self.assertEqual(len(cash['choices']), 9)
            self.assertEqual((cash['columns'], cash['panel_width']), (2, 150))
            self.assertEqual(cash['other_label'], 'Other (type)')
            self.assertEqual(fields['rd_cash_total']['field_config'].get('product_of'),
                             ['rd_stolen_name', 'rd_cash_note_count'])
            self.assertEqual(fields['rd_cash_note_count']['field_label'], 'Count of Notes (e.g. 80)')
            atm = 'ATM and Banking Related'
            for key in ('rd_cash_note_count', 'rd_cash_total'):
                self.assertIn(atm, fields[key]['depends_on_value'].split('|'), key)
            for key in ('rd_stolen_description', 'rd_stolen_value'):
                self.assertNotIn(atm, fields[key]['field_config']['show_for_types'], key)
            self.assertEqual(name_cfg['type_labels'].get(atm), 'Cash')
            self.assertEqual(name_cfg['type_pickers'][atm]['choices'], cash['choices'])
            self.assertEqual(fields['rd_cash_total']['field_label'], 'Total (e.g. ₹50,000 / USD 500)')
            self.assertLess(fields['rd_cash_note_count']['display_order'],
                            fields['rd_cash_total']['display_order'])
            stone = name_cfg.get('type_pickers', {}).get('Diamond and Precious Stone')
            self.assertEqual(stone['choices'], ['Diamond', 'Ruby', 'Sapphire', 'Emerald'])
            self.assertEqual(stone['other_label'], 'Other (type)')
            desc = fields['rd_stolen_description']
            self.assertIn('Diamond and Precious Stone', desc['field_config']['show_for_types'])
            self.assertLess(desc['display_order'], fields['rd_ornament_value']['display_order'])
            self.assertGreater(desc['display_order'], fields['rd_stolen_name']['display_order'])
            metal_types = fields['rd_ornament_metal']['depends_on_value'].split('|')
            self.assertNotIn('Diamond and Precious Stone', metal_types)
            self.assertIn('Precious Metal / Jewellery', metal_types)
            agri = name_cfg.get('type_pickers', {}).get('Agricultural Produce')
            self.assertEqual(agri['choices'], ['Yield', 'Motor pump', 'Cable', 'Solar plates'])
            self.assertEqual(agri['other_label'], 'Other (type)')
            self.assertEqual(name_cfg.get('type_labels', {}).get('Agricultural Produce'),
                             'Agricultural Product')
            self.assertEqual(name_cfg.get('type_labels', {}).get('Metal Wire / Cable'),
                             'Name of Metal Wire')
            vt = (fields['rd_vehicle_type'].get('field_config') or {}).get(
                'type_pickers', {}).get('Vehicle')
            self.assertEqual(len(vt['choices']), 5)
            self.assertNotIn('Other Vehicle', vt['choices'])
            self.assertEqual((vt['other_label'], vt['per_line']), ('Other Vehicle', 1))
            self.assertEqual(
                (fields['rd_stolen_name'].get('field_config') or {}).get('type_labels', {}).get('Vehicle'),
                'Vehicle Name')
            # No field is required: the register shows no "*"
            required = {k for k, f in fields.items() if k.startswith('rd_') and f['is_required']}
            self.assertEqual(required, set())

    def test_conditions_match_property_type_options(self):
        # Every value a section waits for is an option of the checkbox list,
        # and no option has a comma (a stored list can be split at commas).
        options = set(OptionValue.objects.filter(option_group='robbery_property_types')
                      .values_list('option_value', flat=True))
        self.assertEqual(len(options), 14)
        self.assertFalse([o for o in options if ',' in o])
        waits = self.tmpl.fields.filter(depends_on_field_key='rd_property_types')
        for f in waits:
            for value in f.depends_on_value.split('|'):
                self.assertIn(value, options, f'{f.field_key} waits for unknown option {value!r}')
        # Lists too long for depends_on_value (field_config show_for_types)
        for f in self.tmpl.fields.all():
            for value in (f.field_config or {}).get('show_for_types', []):
                self.assertIn(value, options, f'{f.field_key} shows for unknown option {value!r}')

    def test_values_saved_as_table_rows_and_loaded_back(self):
        with TenantContext('maharashtra'):
            payload = self._payload()
            case = self._case('ROB_TEST_1', 'Robbery')
            case.extra_fields = payload['extra_fields']
            case.save()
            _save_case_child_entities(case, payload)

            rows = {(v.field_def.field_key, v.row_no): v.field_value
                    for v in CaseExtraFieldValue.objects.filter(case=case).select_related('field_def')}
            # Each item's fields carry the item's row number
            self.assertEqual(rows[('rd_stolen_name', 2)], 'Motorcycle')
            self.assertEqual(rows[('rd_property_types', 3)], 'Cash')
            self.assertEqual(rows[('rd_ornament_metal_other', 1)], 'White Gold')
            self.assertEqual(rows[('rd_ornament_metal', 0)], 'Gold')   # Metal dropdown
            self.assertEqual(rows[('rd_vehicle_type', 2)], 'Two Wheeler (Motorcycle / Scooter / Moped)')
            self.assertEqual(rows[('rd_vehicle_engine_number', 2)], 'ENG123')
            self.assertEqual(rows[('rd_vehicle_photo', 2)], 'Yes')
            self.assertEqual(rows[('rd_cash_total', 3)], '₹50,000')
            self.assertEqual(rows[('rd_recovered', 2)], 'Yes')
            self.assertEqual(rows[('rd_recovered_value', 2)], '65000')
            self.assertEqual(rows[('rd_returned_to_owner', 2)], 'Yes')
            self.assertEqual(rows[('rd_injured_death_datetime', 0)], '28/10/2026 22:15')
            self.assertEqual(rows[('rd_injured_died', 1)], 'No')
            self.assertEqual(rows[('rd_deceased_address', 0)], 'Main Road, Wardha')
            self.assertEqual(rows[('rd_viscera_fsl_date', 0)], '30/10/2026 10:00')

            # Moved out of the JSON; other keys kept.
            case.refresh_from_db()
            self.assertEqual(case.extra_fields.get('keep_me'), 'yes')
            self.assertFalse({k for k in case.extra_fields if k.startswith('rd_')})

            loaded = table_values_for_case(case)
            self.assertEqual([p['rd_property_types'] for p in loaded['rd_stolen_props']],
                             ['Precious Metal / Jewellery', 'Precious Metal / Jewellery', 'Vehicle', 'Cash'])
            self.assertEqual([p['rd_injured_name'] for p in loaded['rd_injured_persons']],
                             ['Ramesh Patil', 'Suman Patil'])
            self.assertEqual(loaded['rd_stolen_props'][1]['rd_ornament_value'], '30000')
            self.assertEqual(loaded['rd_deceased_persons'][0]['rd_postmortem_date'], '29/10/2026 11:30')

    def test_dacoity_case_saved_too(self):
        with TenantContext('maharashtra'):
            values = {'rd_stolen_props': [{'rd_property_types': 'Cash', 'rd_stolen_name': 'Cash Box',
                                           'rd_cash_total': '₹10,000'}]}
            case = self._case('DAC_TEST_1', 'Dacoity')
            case.extra_fields = {**values}
            case.save()
            _save_case_child_entities(case, {**values, 'extra_fields': dict(values)})
            loaded = table_values_for_case(case)
            self.assertEqual(loaded['rd_stolen_props'][0]['rd_stolen_name'], 'Cash Box')
            self.assertEqual(loaded['rd_stolen_props'][0]['rd_cash_total'], '₹10,000')
