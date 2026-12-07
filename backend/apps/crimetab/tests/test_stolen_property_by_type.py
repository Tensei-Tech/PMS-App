import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.cases.models import CaseRecord
from apps.core.tenancy import TenantContext
from apps.crimetab.models import (
    CaseCategory,
    CaseExtraFieldValue,
    CategoryFieldTemplate,
    FieldTemplate,
    FieldTemplateField,
    OptionValue,
)
from apps.crimetab.services.table_field_values import table_values_for_case
from apps.crimetab.views import _save_case_child_entities

MIG = importlib.import_module('apps.crimetab.migrations.0203_stolen_property_one_line_per_type')
METAL = importlib.import_module('apps.crimetab.migrations.0205_stolen_property_metal_dropdown')
RECOVERY = importlib.import_module('apps.crimetab.migrations.0206_recovered_property_from_stolen_items')
VIEW = importlib.import_module('apps.crimetab.migrations.0207_recovered_property_own_section')


def _ensure_templates():
    """The two templates as migrated (built from their migrations when missing)."""
    # 0270 later made Theft's list a copy of Robbery's (and removed the per-type
    # questions these tests check): on a migrated database, build Theft afresh
    theft = FieldTemplate.objects.filter(template_name=MIG.THEFT).first()
    if theft and not theft.fields.filter(field_key='theft_vehicle_number').exists():
        theft.delete()
    if not FieldTemplate.objects.filter(template_name=MIG.THEFT).exists():
        importlib.import_module(
            'apps.crimetab.migrations.0101_theft_template_fields_in_table').seed(django_apps, None)
    if not FieldTemplate.objects.filter(template_name=MIG.ROBBERY).exists():
        importlib.import_module(
            'apps.crimetab.migrations.0143_robbery_dacoity_extra_fields').forwards(django_apps, None)
    # Added to Theft by 0136 (not run when the test database is built)
    FieldTemplateField.objects.get_or_create(
        template=FieldTemplate.objects.get(template_name=MIG.THEFT),
        field_key='theft_other_precious_metal',
        defaults={'field_label': 'Other Precious Metal Name (Type)', 'field_source': 'custom',
                  'field_type': 'text', 'section': 'A. Metal and Precious Metal / Jewellery',
                  'display_order': 2008, 'depends_on_field_key': 'theft_types',
                  'depends_on_value': MIG.T_A})
    MIG.forwards(django_apps, None)
    importlib.import_module(
        'apps.crimetab.migrations.0204_robbery_dacoity_fields_optional').forwards(django_apps, None)
    METAL.forwards(django_apps, None)
    RECOVERY.forwards(django_apps, None)
    VIEW.forwards(django_apps, None)


class StolenPropertyByTypeTests(TestCase):
    """Theft and Robbery / Dacoity: each stolen item has its type and that type's fields."""

    def setUp(self):
        _ensure_templates()

    def _fields(self, tmpl):
        return {f.field_key: f for f in FieldTemplateField.objects.filter(template__template_name=tmpl)}

    def _theft_like_robbery(self):
        """0270 (run first on CI) made Theft's list a copy of Robbery's."""
        return FieldTemplateField.objects.filter(
            field_key='theft_types', options_source='/api/options/theft_property_types/').exists()

    def _skip_if_theft_like_robbery(self):
        if self._theft_like_robbery():
            self.skipTest("Theft's old per-type fields: replaced by 0270 (see its own tests)")

    def test_list_is_shown_by_type(self):
        for tmpl, lst, type_key, untyped in ((MIG.THEFT, MIG.T_LIST, MIG.T_TYPE, 'Other Theft'),
                                             (MIG.ROBBERY, MIG.R_LIST, MIG.R_TYPE, 'Other')):
            f = self._fields(tmpl)
            self.assertEqual(f[lst].field_config.get('layout'), 'by_type')
            self.assertEqual(f[lst].field_config.get('type_field'), type_key)
            self.assertEqual(f[lst].field_config.get('untyped_as'), untyped)
            t = f[type_key]
            self.assertEqual((t.field_type, t.parent_field_key, t.field_label),
                             ('dropdown', lst, 'Type of Property'))

    def test_type_fields_are_item_fields(self):
        self._skip_if_theft_like_robbery()
        f = self._fields(MIG.THEFT)
        for key, _, _, _ in MIG.THEFT_ITEM:
            if key in f:
                self.assertEqual(f[key].parent_field_key, MIG.T_LIST, key)
                self.assertEqual(f[key].section, MIG.T_SEC, key)
        # e.g. a vehicle's number shows on a Vehicle Theft line, its other
        # wire type on a line whose wire type is Other
        self.assertEqual((f['theft_vehicle_number'].depends_on_field_key,
                          f['theft_vehicle_number'].depends_on_value), ('theft_types', 'Vehicle Theft'))
        self.assertEqual(f['theft_cable_type_other'].depends_on_field_key, 'theft_cable_type')
        # (Name of Ornament: removed later by 0220, so absent on a migrated database)
        if 'theft_ornament_name' in f:
            self.assertEqual(f['theft_ornament_name'].depends_on_value, MIG.T_A)
        # Lines are in the order of the list
        first = METAL.ORDER[MIG.THEFT]   # 0205: Metal right after the name
        line = first + [k for k, *_ in MIG.THEFT_ITEM if k not in first]
        orders = [f[k].display_order for k in line if k in f]
        self.assertEqual(orders, sorted(orders))
        # Spot details stay a section of their own (removed later by 0270)
        if 'theft_exact_place' in f:
            self.assertFalse(f['theft_exact_place'].parent_field_key)

    def test_yes_no_questions_are_checkboxes(self):
        self._skip_if_theft_like_robbery()
        f = self._fields(MIG.THEFT)
        for key in ('theft_vehicle_photo', 'theft_animal_vet_certificate',
                    'theft_electronic_bill_available', 'theft_agri_farm_equipment'):
            self.assertEqual(f[key].field_type, 'checkbox', key)
        # (Robbery's vehicle Photo / Ownership Document ticks: see 0230, in the
        # Robbery / Dacoity tests)
        # Spot / investigation questions are not item fields: unchanged
        self.assertEqual(f['theft_spot_photo_taken'].field_type, 'radio')

    def test_metal_is_one_dropdown(self):
        # 0205: Gold / Silver / Platinum ticks became the item's Metal dropdown
        for tmpl, metal, other, gone, first in (
                (MIG.THEFT, 'theft_ornament_metal', 'theft_other_precious_metal',
                 {'theft_gold', 'theft_silver', 'theft_platinum'}, 'theft_stolen_name'),
                (MIG.ROBBERY, 'rd_ornament_metal', 'rd_ornament_metal_other',
                 {'rd_gold', 'rd_silver', 'rd_platinum', 'rd_other_metal_name'}, 'rd_stolen_name')):
            f = self._fields(tmpl)
            self.assertFalse(gone & set(f), tmpl)
            m = f[metal]
            self.assertEqual((m.field_label, m.field_type), ('Metal', 'dropdown'))
            self.assertTrue(m.options_source, metal)
            self.assertEqual(f[other].field_label, 'Other Metal')
            self.assertEqual((f[other].depends_on_field_key, f[other].depends_on_value), (metal, 'Other'))
            # Metal comes right after Name of Property
            self.assertEqual(m.display_order, f[first].display_order + 1)
        self.assertEqual(
            list(OptionValue.objects.filter(option_group=METAL.METAL_GROUP)
                 .order_by('display_order').values_list('option_value', flat=True)),
            ['Gold', 'Silver', 'Platinum', 'Other'])

    def test_metal_backwards_and_forwards_again(self):
        METAL.backwards(django_apps, None)
        f = self._fields(MIG.THEFT)
        self.assertEqual(f['theft_gold'].field_type, 'checkbox')
        self.assertEqual(f['theft_gold'].parent_field_key, MIG.T_LIST)
        self.assertEqual(f['theft_ornament_metal'].field_type, 'text')
        self.assertEqual(f['theft_other_precious_metal'].depends_on_field_key, MIG.T_TYPE)
        self.assertIn('rd_other_metal_name', self._fields(MIG.ROBBERY))
        METAL.forwards(django_apps, None)
        METAL.forwards(django_apps, None)   # idempotent
        self.assertNotIn('theft_gold', self._fields(MIG.THEFT))

    def test_sub_lists_and_auto_totals_removed(self):
        f, r = self._fields(MIG.THEFT), self._fields(MIG.ROBBERY)
        self.assertFalse({'theft_ornaments', 'theft_stolen_total_value'} & set(f))
        self.assertFalse({'rd_ornaments', 'rd_ornaments_total_value'} & set(r))

    def test_show_for_types_and_values_are_real_options(self):
        theft_group = 'theft_property_types' if self._theft_like_robbery() else 'theft_types'
        for tmpl, group in ((MIG.THEFT, theft_group), (MIG.ROBBERY, 'robbery_property_types')):
            options = set(OptionValue.objects.filter(option_group=group)
                          .values_list('option_value', flat=True))
            for f in self._fields(tmpl).values():
                cfg = f.field_config or {}
                for v in cfg.get('show_for_types', []):
                    self.assertIn(v, options, f'{f.field_key}: {v!r}')
                if f.depends_on_field_key in (MIG.T_TYPE, MIG.R_TYPE) and f.depends_on_value:
                    for v in f.depends_on_value.split('|'):
                        self.assertIn(v, options, f'{f.field_key}: {v!r}')
                self.assertLessEqual(len(f.depends_on_value or ''), 100, f.field_key)
        if self._theft_like_robbery():
            return
        # Every type with its own value field is summed; others use Value
        f = self._fields(MIG.THEFT)
        summed = {k for k, x in f.items() if (x.field_config or {}).get('sum_value')}
        self.assertIn('theft_electronic_approx_value', summed)
        self.assertIn('Vehicle Theft', f['theft_stolen_value'].field_config['show_for_types'])

    def test_theft_items_saved_per_row_and_loaded_back(self):
        self._skip_if_theft_like_robbery()
        cat = CaseCategory.objects.filter(category_name__iexact='Theft').first() or \
            CaseCategory.objects.create(category_name='Theft', category_code='TEST_THEFT_BT')
        CategoryFieldTemplate.objects.get_or_create(
            category=cat, template=FieldTemplate.objects.get(template_name=MIG.THEFT))
        values = {'theft_stolen_props': [
            {'theft_types': 'Mobile and Electronic Instrument', 'theft_stolen_name': 'Mobile',
             'theft_electronic_item_type': 'Mobile Phone', 'theft_electronic_imei1': '861234567890123',
             'theft_electronic_bill_available': True, 'theft_electronic_approx_value': '14500'},
            {'theft_types': 'Mobile and Electronic Instrument', 'theft_stolen_name': 'Laptop',
             'theft_electronic_item_type': 'Laptop', 'theft_electronic_serial_no': 'SN7KQ2X',
             'theft_electronic_bill_available': False},
            {'theft_types': 'Vehicle Theft', 'theft_stolen_name': 'Activa',
             'theft_vehicle_number': 'MH31AB1234', 'theft_vehicle_photo': True,
             'theft_stolen_value': '60000'},
        ]}
        with TenantContext('maharashtra'):
            case = CaseRecord.objects.create(
                id='THEFT_BT_1', case_number='CR/THEFT_BT_1', title='TEST', sub_category='Theft',
                module_key='form_1_5', station_name='TEST Station', extra_fields=dict(values))
            _save_case_child_entities(case, {**values, 'extra_fields': dict(values)})
            rows = {(v.field_def.field_key, v.row_no): v.field_value
                    for v in CaseExtraFieldValue.objects.filter(case=case).select_related('field_def')}
            self.assertEqual(rows[('theft_electronic_imei1', 0)], '861234567890123')
            self.assertEqual(rows[('theft_electronic_serial_no', 1)], 'SN7KQ2X')
            self.assertEqual(rows[('theft_electronic_bill_available', 0)], 'Yes')
            self.assertEqual(rows[('theft_electronic_bill_available', 1)], 'No')
            self.assertEqual(rows[('theft_vehicle_number', 2)], 'MH31AB1234')
            self.assertEqual(rows[('theft_types', 2)], 'Vehicle Theft')
            loaded = table_values_for_case(case)['theft_stolen_props']
            self.assertEqual([r['theft_types'] for r in loaded],
                             ['Mobile and Electronic Instrument', 'Mobile and Electronic Instrument',
                              'Vehicle Theft'])
            self.assertEqual(loaded[2]['theft_vehicle_photo'], 'Yes')

    def test_backwards_restores_and_forwards_again(self):
        # A migrated database already removed Name of Ornament (0220 Theft,
        # 0221 Robbery / Dacoity): put it back first, as 0203 found it
        for name in ('0221_stolen_property_precious_metal_name',
                     '0220_theft_precious_metal_no_ornament_name'):
            importlib.import_module(f'apps.crimetab.migrations.{name}').backwards(django_apps, None)
        MIG.backwards(django_apps, None)
        f = self._fields(MIG.THEFT)
        self.assertEqual((f['theft_types'].field_type, f['theft_types'].parent_field_key),
                         ('multi_select', None))
        self.assertEqual(f['theft_vehicle_photo'].field_type, 'radio')
        self.assertEqual(f['theft_ornament_name'].parent_field_key, 'theft_ornaments')
        self.assertIn('theft_ornaments', f)
        self.assertNotIn('layout', f['theft_stolen_props'].field_config or {})
        r = self._fields(MIG.ROBBERY)
        self.assertEqual(r['rd_ornament_name'].parent_field_key, 'rd_ornaments')
        self.assertIn('rd_ornaments_total_value', r)
        self.assertEqual(r['rd_cash_total'].depends_on_value, 'Cash')

        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        f = self._fields(MIG.THEFT)
        self.assertEqual(f['theft_types'].parent_field_key, MIG.T_LIST)
        self.assertNotIn('theft_ornaments', f)


class NoRequiredFieldsTests(TestCase):
    """0204: nothing in Theft or Robbery / Dacoity is required."""

    def setUp(self):
        _ensure_templates()
        self.mig = importlib.import_module('apps.crimetab.migrations.0204_robbery_dacoity_fields_optional')
        self.mig.forwards(django_apps, None)

    def _required(self):
        return set(FieldTemplateField.objects.filter(
            template__template_name__in=self.mig.TEMPLATES, is_required=True)
            .values_list('field_key', flat=True))

    def test_nothing_required(self):
        self.assertEqual(self._required(), set())

    def test_backwards_makes_the_nine_required_again(self):
        self.mig.backwards(django_apps, None)
        # rd_recovered_name is gone since 0206 (recovery is on the stolen items)
        present = set(FieldTemplateField.objects.filter(
            template__template_name__in=self.mig.TEMPLATES).values_list('field_key', flat=True))
        self.assertEqual(self._required(), set(self.mig.REQUIRED_BEFORE) & present)
        self.mig.forwards(django_apps, None)
        self.assertEqual(self._required(), set())


class RecoveredPropertyTests(TestCase):
    """0206: Recovered Property is recorded on each stolen item."""

    def setUp(self):
        _ensure_templates()

    def _fields(self, tmpl):
        return {f.field_key: f for f in FieldTemplateField.objects.filter(template__template_name=tmpl)}

    def _theft_like_robbery(self):
        """0270 (run first on CI) made Theft's list a copy of Robbery's."""
        return FieldTemplateField.objects.filter(
            field_key='theft_types', options_source='/api/options/theft_property_types/').exists()

    def _skip_if_theft_like_robbery(self):
        if self._theft_like_robbery():
            self.skipTest("Theft's old per-type fields: replaced by 0270 (see its own tests)")

    def test_recovery_fields_are_item_fields(self):
        for tmpl, lst, fields in ((MIG.THEFT, MIG.T_LIST, RECOVERY.THEFT_RECOVERY),
                                  (MIG.ROBBERY, MIG.R_LIST, RECOVERY.ROBBERY_RECOVERY)):
            f = self._fields(tmpl)
            cfg = f[lst].field_config
            self.assertEqual(cfg['recovery_section'], 'Recovered Property')
            self.assertEqual(cfg['recovered_field'], fields[0][0])
            self.assertIn(cfg['name_field'], f)
            self.assertEqual(cfg['layout'], 'by_type')   # 0203 setting kept
            labels = []
            for key, label, ftype, _ in fields:
                x = f[key]
                self.assertEqual((x.parent_field_key, x.field_type), (lst, ftype), key)
                self.assertEqual(x.field_config.get('part'), 'recovery', key)
                self.assertFalse(x.is_required, key)
                labels.append(x.field_label)
            self.assertEqual(labels, ['Recovered', 'Recovery Date', 'Recovered From',
                                      'Recovered Value (₹)', 'Returned to Owner', 'Handed Over To'])
            value_key = fields[3][0]
            self.assertTrue(f[value_key].field_config.get('recovery_value'))
            self.assertFalse(f[value_key].field_config.get('sum_value'))   # not a stolen value

    def test_separate_recovered_lists_removed(self):
        self.assertNotIn('theft_recovered_property_name', self._fields(MIG.THEFT))
        r = self._fields(MIG.ROBBERY)
        self.assertFalse({'rd_recovered_props', 'rd_recovered_name', 'rd_recovered_description'} & set(r))

    def test_recovery_saved_on_the_item_row(self):
        cat = CaseCategory.objects.filter(category_name__iexact='Theft').first() or \
            CaseCategory.objects.create(category_name='Theft', category_code='TEST_THEFT_RC')
        CategoryFieldTemplate.objects.get_or_create(
            category=cat, template=FieldTemplate.objects.get(template_name=MIG.THEFT))
        values = {'theft_stolen_props': [
            {'theft_types': 'Cash', 'theft_stolen_name': 'Cash', 'theft_cash_total': '5000'},
            {'theft_types': 'Vehicle Theft', 'theft_stolen_name': 'Activa', 'theft_stolen_value': '60000',
             'theft_recovered': True, 'theft_recovered_date': '20/11/2026',
             'theft_recovered_value': '60000', 'theft_return_to_owner': True,
             'theft_who_gave_it': 'Complainant'},
        ]}
        with TenantContext('maharashtra'):
            case = CaseRecord.objects.create(
                id='THEFT_RC_1', case_number='CR/THEFT_RC_1', title='TEST', sub_category='Theft',
                module_key='form_1_5', station_name='TEST Station', extra_fields=dict(values))
            _save_case_child_entities(case, {**values, 'extra_fields': dict(values)})
            loaded = table_values_for_case(case)['theft_stolen_props']
            self.assertNotIn('theft_recovered', loaded[0])
            self.assertEqual(loaded[1]['theft_recovered'], 'Yes')
            self.assertEqual(loaded[1]['theft_recovered_date'], '20/11/2026')
            self.assertEqual(loaded[1]['theft_return_to_owner'], 'Yes')
            self.assertEqual(loaded[1]['theft_who_gave_it'], 'Complainant')

    def test_backwards_and_forwards_again(self):
        RECOVERY.backwards(django_apps, None)
        f, r = self._fields(MIG.THEFT), self._fields(MIG.ROBBERY)
        self.assertNotIn('theft_recovered', f)
        self.assertEqual((f['theft_return_to_owner'].field_type, f['theft_return_to_owner'].parent_field_key),
                         ('radio', None))
        self.assertIn('theft_recovered_property_name', f)
        self.assertNotIn('recovery_section', f[MIG.T_LIST].field_config)
        self.assertEqual(r['rd_recovered_value'].parent_field_key, 'rd_recovered_props')
        self.assertIn('rd_recovered_props', r)
        self.assertNotIn('rd_recovered', r)
        RECOVERY.forwards(django_apps, None)
        RECOVERY.forwards(django_apps, None)   # idempotent
        self.assertEqual(self._fields(MIG.THEFT)['theft_return_to_owner'].field_type, 'checkbox')


class RecoveredPropertyTabTests(TestCase):
    """0207: Recovered Property is a section (tab) of its own."""

    def setUp(self):
        _ensure_templates()

    def _f(self, tmpl, key):
        return FieldTemplateField.objects.get(template__template_name=tmpl, field_key=key)

    def test_view_field_in_its_own_section(self):
        for tmpl, (key, source, section, order) in VIEW.VIEWS.items():
            f = self._f(tmpl, key)
            self.assertEqual((f.field_label, f.field_type, f.section, f.display_order),
                             ('Recovered Property', 'repeating_group', section, order))
            self.assertFalse(f.parent_field_key)
            self.assertEqual(f.field_config, {'layout': 'recovery_of', 'source': source})
            # It has no fields of its own: the answers are on the stolen items
            self.assertFalse(FieldTemplateField.objects.filter(
                template__template_name=tmpl, parent_field_key=key).exists())
            self.assertNotEqual(section, self._f(tmpl, source).section)

    def test_view_saves_nothing_of_its_own(self):
        cat = CaseCategory.objects.filter(category_name__iexact='Theft').first() or             CaseCategory.objects.create(category_name='Theft', category_code='TEST_THEFT_VW')
        CategoryFieldTemplate.objects.get_or_create(
            category=cat, template=FieldTemplate.objects.get(template_name=MIG.THEFT))
        values = {'theft_recovered_view': None, 'theft_stolen_props': [
            {'theft_types': 'Cash', 'theft_stolen_name': 'Cash', 'theft_recovered': True}]}
        with TenantContext('maharashtra'):
            case = CaseRecord.objects.create(
                id='THEFT_VW_1', case_number='CR/THEFT_VW_1', title='TEST', sub_category='Theft',
                module_key='form_1_5', station_name='TEST Station', extra_fields=dict(values))
            _save_case_child_entities(case, {**values, 'extra_fields': dict(values)})
            keys = set(CaseExtraFieldValue.objects.filter(case=case)
                       .values_list('field_def__field_key', flat=True))
            self.assertNotIn('theft_recovered_view', keys)
            self.assertIn('theft_recovered', keys)

    def test_backwards_and_forwards_again(self):
        VIEW.backwards(django_apps, None)
        self.assertFalse(FieldTemplateField.objects.filter(
            field_key__in=['theft_recovered_view', 'rd_recovered_view']).exists())
        VIEW.forwards(django_apps, None)
        VIEW.forwards(django_apps, None)   # idempotent
        self.assertEqual(FieldTemplateField.objects.filter(
            field_key__in=['theft_recovered_view', 'rd_recovered_view']).count(), 2)



INLINE = importlib.import_module('apps.crimetab.migrations.0214_recovered_property_in_stolen_rows')


class RecoveredPropertyInStolenRowsTests(TestCase):
    """0214: no separate Recovered Property view; recovery is in the stolen rows."""

    def setUp(self):
        _ensure_templates()
        VIEW.forwards(django_apps, None)
        INLINE.forwards(django_apps, None)

    def _views(self):
        return FieldTemplateField.objects.filter(
            field_key__in=[key for key, *_ in VIEW.VIEWS.values()])

    def test_views_removed_recovery_fields_kept(self):
        self.assertFalse(self._views().exists())
        # The recovery fields stay on the stolen items
        for key in ('theft_recovered', 'theft_recovered_value', 'rd_recovered', 'rd_recovered_value'):
            f = FieldTemplateField.objects.get(field_key=key)
            self.assertEqual((f.field_config or {}).get('part'), 'recovery', key)

    def test_backwards_and_forwards_again(self):
        INLINE.backwards(django_apps, None)
        self.assertEqual(self._views().count(), 2)
        INLINE.forwards(django_apps, None)
        INLINE.forwards(django_apps, None)   # idempotent
        self.assertFalse(self._views().exists())


NO_HANDED = importlib.import_module('apps.crimetab.migrations.0215_recovery_no_handed_over_to')


class RecoveryNoHandedOverToTests(TestCase):
    """0215: the Recovery details have no Handed Over To."""

    def setUp(self):
        _ensure_templates()
        NO_HANDED.forwards(django_apps, None)

    def _q(self):
        return FieldTemplateField.objects.filter(field_key__in=list(NO_HANDED.REMOVED))

    def test_removed_and_back(self):
        self.assertFalse(self._q().exists())
        self.assertTrue(FieldTemplateField.objects.filter(field_key='rd_returned_to_owner').exists())
        NO_HANDED.backwards(django_apps, None)
        self.assertEqual(self._q().count(), 2)
        for f in self._q():
            self.assertEqual(f.field_config, {'part': 'recovery'})
            self.assertEqual(f.parent_field_key, NO_HANDED.REMOVED[f.field_key][1])
        NO_HANDED.forwards(django_apps, None)
        NO_HANDED.forwards(django_apps, None)   # idempotent
        self.assertFalse(self._q().exists())
