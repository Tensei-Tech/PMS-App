from django.db import migrations

"""
Migration 0203: stolen property, one line per item, grouped by type (data only)

Theft ("Property / Theft Extra Template") and Robbery / Dacoity ("Robbery /
Dacoity Extra Fields"): each stolen property now has its own type, and that
type's fields are filled in the same line, so a case with many stolen items
(two mobiles, three ornaments, a vehicle) keeps each item's details apart.

For each template:
- The stolen property list gets field_config layout "by_type": the form shows
  it grouped by type, one line per item (DynamicRepeatingGroupWidget).
- The case-level type picker (theft_types / rd_property_types, a multi-select)
  becomes the list's "Type of Property" dropdown, one per item.
- The type sections (Theft A-I; Robbery jewellery, vehicle, cash) move into
  the list: parent_field_key = the stolen property list. Their depends_on
  (on the type) now reads the item's own type. Section = the list's section.
- Yes / No questions of those sections become checkboxes (ticked = Yes;
  values are still saved as "Yes" / "No").
- Name of property shows for every type (the Recovered Property dropdown lists
  the names); Description shows, and Value counts, only for types with no
  value of their own (field_config show_for_types). Value fields are marked
  sum_value for the totals.
- The ornaments sub-lists (theft_ornaments, rd_ornaments) and the auto-sum
  totals (theft_stolen_total_value, rd_ornaments_total_value) are removed:
  ornament fields are now the item's own, and the list shows its totals.
  On 2026-11-26 no case had any saved value for either template.

Backwards puts every field back as it was. Idempotent.
"""

THEFT = 'Property / Theft Extra Template'
ROBBERY = 'Robbery / Dacoity Extra Fields'

T_LIST, T_TYPE = 'theft_stolen_props', 'theft_types'
R_LIST, R_TYPE = 'rd_stolen_props', 'rd_property_types'
T_SEC, R_SEC = 'Stolen Property Details', 'Stolen Property List'

T_A = 'Precious Metal / Jewellery|Any Metal — Copper, Iron, Scrap'
T_OTHERS = ['Religious / Idol / Antique Theft', 'Petrol, Diesel / Fuel Theft',
            'Document Theft', 'Sand / Mineral Theft', 'Other Theft']
R_JEWEL = 'Precious Metal / Jewellery|Any Metal (Copper / Iron / Scrap)|Diamond and Precious Stone'
R_OTHERS = ['Cattle / Animal', 'ATM and Banking Related', 'Mobile and Electronic Instrument',
            'Metal Wire / Cable', 'Agricultural Produce', 'House / Building Materials',
            'Factory / Godown', 'Religious / Antique Property', 'Other']

KEEP = object()  # leave depends_on as it is

# Item fields in line order: (key, field_type or None to keep, depends_on (key, value) /
# KEEP / None, field_config additions)
THEFT_ITEM = [
    (T_TYPE, 'dropdown', None, {}),
    ('theft_type_other', None, KEEP, {}),
    ('theft_stolen_name', None, None, {}),
    ('theft_stolen_description', None, None, {'show_for_types': T_OTHERS}),
    # A. Metal and precious metal / jewellery
    ('theft_gold', 'checkbox', KEEP, {}),
    ('theft_silver', 'checkbox', KEEP, {}),
    ('theft_platinum', 'checkbox', KEEP, {}),
    ('theft_other_precious_metal', None, KEEP, {}),
    ('theft_ornament_name', None, (T_TYPE, T_A), {}),
    ('theft_ornament_metal', None, (T_TYPE, T_A), {}),
    ('theft_ornament_value', None, (T_TYPE, T_A), {'sum_value': True}),
    ('theft_other_metals', None, KEEP, {}),
    ('theft_other_metal_name', None, KEEP, {}),
    # B. Diamond
    ('theft_diamond_stone_type', None, KEEP, {}),
    ('theft_diamond_stone_value', None, KEEP, {'sum_value': True}),
    # C. Vehicle
    ('theft_vehicle_number', None, KEEP, {}),
    ('theft_vehicle_sub_type', None, KEEP, {}),
    ('theft_vehicle_make_model', None, KEEP, {}),
    ('theft_vehicle_reg_number', None, KEEP, {}),
    ('theft_vehicle_chassis_number', None, KEEP, {}),
    ('theft_vehicle_engine_number', None, KEEP, {}),
    ('theft_vehicle_unique_mark', None, KEEP, {}),
    ('theft_vehicle_photo', 'checkbox', KEEP, {}),
    ('theft_vehicle_ownership_doc', 'checkbox', KEEP, {}),
    ('theft_vehicle_purchase_date', None, KEEP, {}),
    # D. Cattle / animal
    ('theft_animal_type', None, KEEP, {}),
    ('theft_animal_type_other', None, KEEP, {}),
    ('theft_animal_details', None, KEEP, {}),
    ('theft_animal_count', None, KEEP, {}),
    ('theft_animal_total_count', None, KEEP, {}),
    ('theft_animal_breed', None, KEEP, {}),
    ('theft_animal_gender', None, KEEP, {}),
    ('theft_animal_age', None, KEEP, {}),
    ('theft_animal_color_marks', None, KEEP, {}),
    ('theft_animal_weight', None, KEEP, {}),
    ('theft_animal_total_value', None, KEEP, {'sum_value': True}),
    ('theft_animal_photo_video', 'checkbox', KEEP, {}),
    ('theft_animal_ownership_proof', 'checkbox', KEEP, {}),
    ('theft_animal_vet_certificate', 'checkbox', KEEP, {}),
    # E. Cash / ATM
    ('theft_cash_total', None, KEEP, {'sum_value': True}),
    ('theft_cash_note_count', None, KEEP, {}),
    # F. Mobile and electronic
    ('theft_electronic_item_type', None, KEEP, {}),
    ('theft_electronic_item_type_other', None, KEEP, {}),
    ('theft_electronic_brand', None, KEEP, {}),
    ('theft_electronic_model', None, KEEP, {}),
    ('theft_electronic_color', None, KEEP, {}),
    ('theft_electronic_imei1', None, KEEP, {}),
    ('theft_electronic_imei2', None, KEEP, {}),
    ('theft_electronic_serial_no', None, KEEP, {}),
    ('theft_electronic_sim_operator', None, KEEP, {}),
    ('theft_electronic_bill_available', 'checkbox', KEEP, {}),
    ('theft_electronic_approx_value', None, KEEP, {'sum_value': True}),
    # G. Wire / cable
    ('theft_cable_type', None, KEEP, {}),
    ('theft_cable_type_other', None, KEEP, {}),
    ('theft_cable_length', None, KEEP, {}),
    ('theft_cable_weight', None, KEEP, {}),
    ('theft_cable_owner_type', None, KEEP, {}),
    ('theft_cable_owner_type_other', None, KEEP, {}),
    ('theft_cable_location', None, KEEP, {}),
    ('theft_cable_location_other', None, KEEP, {}),
    ('theft_cable_approx_value', None, KEEP, {'sum_value': True}),
    # H. Agricultural produce
    ('theft_agri_crop_name', None, KEEP, {}),
    ('theft_agri_quantity', None, KEEP, {}),
    ('theft_agri_unit', None, KEEP, {}),
    ('theft_agri_rate', None, KEEP, {}),
    ('theft_agri_total_value', None, KEEP, {'sum_value': True}),
    ('theft_agri_crop_state', None, KEEP, {}),
    ('theft_agri_farm_equipment', 'checkbox', KEEP, {}),
    # I. House / building materials, factory / godown
    ('theft_building_materials', None, KEEP, {}),
    ('theft_building_material_other', None, KEEP, {}),
    ('theft_building_quantity', None, KEEP, {}),
    ('theft_building_unit', None, KEEP, {}),
    ('theft_building_total_value', None, KEEP, {'sum_value': True}),
    # Types with no value of their own
    ('theft_stolen_value', None, None,
     {'sum_value': True, 'show_for_types': T_OTHERS + ['Vehicle Theft']}),
]

ROBBERY_ITEM = [
    (R_TYPE, 'dropdown', None, {}),
    ('rd_property_type_other', None, KEEP, {}),
    ('rd_stolen_name', None, None, {}),
    ('rd_stolen_description', None, None, {'show_for_types': R_OTHERS}),
    # Jewellery and precious metal
    ('rd_gold', 'checkbox', KEEP, {}),
    ('rd_silver', 'checkbox', KEEP, {}),
    ('rd_platinum', 'checkbox', KEEP, {}),
    ('rd_other_metal_name', None, KEEP, {}),
    ('rd_ornament_name', None, (R_TYPE, R_JEWEL), {}),
    ('rd_ornament_metal', None, (R_TYPE, R_JEWEL), {}),
    ('rd_ornament_metal_other', None, KEEP, {}),
    ('rd_ornament_value', None, (R_TYPE, R_JEWEL), {'sum_value': True}),
    # Vehicle
    ('rd_vehicle_type', None, KEEP, {}),
    ('rd_vehicle_engine_number', None, KEEP, {}),
    ('rd_vehicle_chassis_number', None, KEEP, {}),
    ('rd_vehicle_reg_number', None, KEEP, {}),
    ('rd_vehicle_unique_mark', None, KEEP, {}),
    ('rd_vehicle_photo', 'checkbox', KEEP, {}),
    ('rd_vehicle_ownership_doc', 'checkbox', KEEP, {}),
    # Cash
    ('rd_cash_total', None, KEEP, {'sum_value': True}),
    ('rd_cash_note_count', None, KEEP, {}),
    ('rd_stolen_value', None, None,
     {'sum_value': True, 'show_for_types': R_OTHERS + ['Vehicle']}),
]

PLANS = [
    # template, list key, list section, type key, untyped rows show as, first order, items, removed
    (THEFT, T_LIST, T_SEC, T_TYPE, 'Other Theft', 2003, THEFT_ITEM,
     ['theft_ornaments', 'theft_stolen_total_value']),
    (ROBBERY, R_LIST, R_SEC, R_TYPE, 'Other', 2011, ROBBERY_ITEM,
     ['rd_ornaments', 'rd_ornaments_total_value']),
]

TYPE_LABEL = 'Type of Property'

# ── as the fields were before (for backwards) ─────────────────────────────
# key: (label or None to keep, type, parent, depends_on key, value, section, order)
_TA, _TC, _TV = ('A. Metal and Precious Metal / Jewellery', 'C. Vehicle Theft',
                 'Theft Type')
_B, _D, _E = 'B. Diamond and Precious Stone', 'D. Cattle / Animal Theft', 'E. Cash Theft'
_F, _G = 'F. Mobile and Electronic Instrument', 'G. Metal Wire / Cable Theft'
_H, _I = 'H. Agricultural Produce Theft', 'I. House / Building Materials'
_TT = 'theft_types'


def _theft_before():
    before = {
        T_TYPE: ('Theft Type (select all that apply)', 'multi_select', None, None, None, _TV, 2000),
        'theft_type_other': (None, 'text', None, _TT, 'Other Theft', _TV, 2001),
        'theft_stolen_name': (None, 'text', T_LIST, None, None, T_SEC, 2003),
        'theft_stolen_description': (None, 'text', T_LIST, None, None, T_SEC, 2004),
        'theft_stolen_value': (None, 'number', T_LIST, None, None, T_SEC, 2005),
        'theft_gold': (None, 'radio', None, _TT, T_A, _TA, 2006),
        'theft_silver': (None, 'radio', None, _TT, T_A, _TA, 2007),
        'theft_other_precious_metal': (None, 'text', None, _TT, T_A, _TA, 2008),
        'theft_platinum': (None, 'radio', None, _TT, T_A, _TA, 2008),
        'theft_ornament_name': (None, 'text', 'theft_ornaments', None, None, _TA, 2010),
        'theft_ornament_metal': (None, 'text', 'theft_ornaments', None, None, _TA, 2011),
        'theft_ornament_value': (None, 'number', 'theft_ornaments', None, None, _TA, 2012),
        'theft_other_metals': (None, 'multi_select', None, _TT, T_A, _TA, 2013),
        'theft_other_metal_name': (None, 'text', None, 'theft_other_metals', 'Other Metal', _TA, 2014),
    }
    sections = [
        (_B, 2015, 'Diamond and Precious Stone', [
            ('theft_diamond_stone_type', 'text'), ('theft_diamond_stone_value', 'number')]),
        (_TC, 2017, 'Vehicle Theft', [
            ('theft_vehicle_number', 'text'), ('theft_vehicle_sub_type', 'dropdown'),
            ('theft_vehicle_make_model', 'text'), ('theft_vehicle_reg_number', 'text'),
            ('theft_vehicle_chassis_number', 'text'), ('theft_vehicle_engine_number', 'text'),
            ('theft_vehicle_unique_mark', 'text'), ('theft_vehicle_photo', 'radio'),
            ('theft_vehicle_ownership_doc', 'radio'), ('theft_vehicle_purchase_date', 'date')]),
        (_D, 2027, 'Cattle / Animal Theft', [
            ('theft_animal_details', 'textarea'), ('theft_animal_type', 'dropdown'),
            ('theft_animal_type_other', 'text'), ('theft_animal_count', 'number'),
            ('theft_animal_total_count', 'number'), ('theft_animal_breed', 'text'),
            ('theft_animal_gender', 'dropdown'), ('theft_animal_age', 'text'),
            ('theft_animal_color_marks', 'text'), ('theft_animal_weight', 'text'),
            ('theft_animal_total_value', 'number'), ('theft_animal_photo_video', 'radio'),
            ('theft_animal_ownership_proof', 'radio'), ('theft_animal_vet_certificate', 'radio')]),
        (_E, 2041, 'Cash|ATM and Banking Related', [
            ('theft_cash_total', 'number'), ('theft_cash_note_count', 'text')]),
        (_F, 2043, 'Mobile and Electronic Instrument', [
            ('theft_electronic_item_type', 'dropdown'), ('theft_electronic_item_type_other', 'text'),
            ('theft_electronic_brand', 'text'), ('theft_electronic_model', 'text'),
            ('theft_electronic_color', 'text'), ('theft_electronic_imei1', 'text'),
            ('theft_electronic_imei2', 'text'), ('theft_electronic_serial_no', 'text'),
            ('theft_electronic_sim_operator', 'text'), ('theft_electronic_bill_available', 'radio'),
            ('theft_electronic_approx_value', 'number')]),
        (_G, 2054, 'Metal Wire / Cable Theft', [
            ('theft_cable_type', 'dropdown'), ('theft_cable_type_other', 'text'),
            ('theft_cable_length', 'number'), ('theft_cable_weight', 'number'),
            ('theft_cable_owner_type', 'dropdown'), ('theft_cable_owner_type_other', 'text'),
            ('theft_cable_location', 'dropdown'), ('theft_cable_location_other', 'text'),
            ('theft_cable_approx_value', 'number')]),
        (_H, 2063, 'Agricultural Produce Theft', [
            ('theft_agri_crop_name', 'text'), ('theft_agri_quantity', 'number'),
            ('theft_agri_unit', 'dropdown'), ('theft_agri_rate', 'number'),
            ('theft_agri_total_value', 'number'), ('theft_agri_crop_state', 'dropdown'),
            ('theft_agri_farm_equipment', 'radio')]),
        (_I, 2070, 'House / Building Materials|Factory / Godown Theft', [
            ('theft_building_materials', 'multi_select'), ('theft_building_material_other', 'text'),
            ('theft_building_quantity', 'number'), ('theft_building_unit', 'text'),
            ('theft_building_total_value', 'number')]),
    ]
    # Fields that depended on another item field, not on the type
    own_parent = {
        'theft_animal_type_other': ('theft_animal_type', 'Other'),
        'theft_electronic_item_type_other': ('theft_electronic_item_type', 'Other Electronic'),
        'theft_cable_type_other': ('theft_cable_type', 'Other'),
        'theft_cable_owner_type_other': ('theft_cable_owner_type', 'Other'),
        'theft_cable_location_other': ('theft_cable_location', 'Other'),
        'theft_building_material_other': ('theft_building_materials', 'Other'),
    }
    for section, first, show, fields in sections:
        for i, (key, ftype) in enumerate(fields):
            dep_key, dep_val = own_parent.get(key, (_TT, show))
            before[key] = (None, ftype, None, dep_key, dep_val, section, first + i)
    return before


def _robbery_before():
    rt = R_TYPE
    sj, sv, sc = 'Jewellery & Precious Metal Details', 'Vehicle Details', 'Cash Details'
    return {
        R_TYPE: ('Type of Property Stolen (select all that apply)', 'multi_select', '', None, None,
                 'Type of Property Stolen', 2020),
        'rd_property_type_other': (None, 'text', '', rt, 'Other', 'Type of Property Stolen', 2021),
        'rd_stolen_name': (None, 'text', R_LIST, None, None, R_SEC, 2011),
        'rd_stolen_description': (None, 'text', R_LIST, None, None, R_SEC, 2012),
        'rd_stolen_value': (None, 'number', R_LIST, None, None, R_SEC, 2013),
        'rd_gold': (None, 'radio', '', rt, R_JEWEL, sj, 2030),
        'rd_silver': (None, 'radio', '', rt, R_JEWEL, sj, 2031),
        'rd_platinum': (None, 'radio', '', rt, R_JEWEL, sj, 2032),
        'rd_other_metal_name': (None, 'text', '', rt, R_JEWEL, sj, 2033),
        'rd_ornament_name': (None, 'text', 'rd_ornaments', None, None, sj, 2035),
        'rd_ornament_metal': (None, 'dropdown', 'rd_ornaments', None, None, sj, 2036),
        'rd_ornament_metal_other': (None, 'text', 'rd_ornaments', 'rd_ornament_metal', 'Other', sj, 2037),
        'rd_ornament_value': (None, 'number', 'rd_ornaments', None, None, sj, 2038),
        'rd_vehicle_type': (None, 'dropdown', '', rt, 'Vehicle', sv, 2040),
        'rd_vehicle_engine_number': (None, 'text', '', rt, 'Vehicle', sv, 2041),
        'rd_vehicle_chassis_number': (None, 'text', '', rt, 'Vehicle', sv, 2042),
        'rd_vehicle_reg_number': (None, 'text', '', rt, 'Vehicle', sv, 2043),
        'rd_vehicle_unique_mark': (None, 'text', '', rt, 'Vehicle', sv, 2044),
        'rd_vehicle_photo': (None, 'radio', '', rt, 'Vehicle', sv, 2045),
        'rd_vehicle_ownership_doc': (None, 'radio', '', rt, 'Vehicle', sv, 2046),
        'rd_cash_total': (None, 'text', '', rt, 'Cash', sc, 2050),
        'rd_cash_note_count': (None, 'text', '', rt, 'Cash', sc, 2051),
    }


# Removed fields, recreated by backwards
REMOVED = {
    THEFT: [
        dict(field_key='theft_ornaments', field_label='Ornaments', field_type='repeating_group',
             section=_TA, display_order=2009, depends_on_field_key=_TT, depends_on_value=T_A),
        dict(field_key='theft_stolen_total_value', field_label='Total Value (₹)', field_type='number',
             section=T_SEC, display_order=2005,
             options_source='sum:theft_stolen_props.theft_stolen_value'),
    ],
    ROBBERY: [
        dict(field_key='rd_ornaments', field_label='Ornaments & Items Breakdown',
             field_type='repeating_group', section='Jewellery & Precious Metal Details',
             display_order=2034, depends_on_field_key=R_TYPE, depends_on_value=R_JEWEL,
             parent_field_key=''),
        dict(field_key='rd_ornaments_total_value', field_label='Total Value (₹)', field_type='number',
             section='Jewellery & Precious Metal Details', display_order=2039,
             depends_on_field_key=R_TYPE, depends_on_value=R_JEWEL,
             options_source='sum:rd_ornaments.rd_ornament_value', parent_field_key=''),
    ],
}

_CONFIG_KEYS = ('sum_value', 'show_for_types')
_LIST_CONFIG_KEYS = ('layout', 'type_field', 'untyped_as')


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')

    for tmpl_name, list_key, section, type_key, untyped, first, items, removed in PLANS:
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        fields = {f.field_key: f for f in FieldTemplateField.objects.filter(template=tmpl)}
        lst = fields.get(list_key)
        if lst is None:
            continue
        cfg = dict(lst.field_config or {})
        cfg.update({'layout': 'by_type', 'type_field': type_key, 'untyped_as': untyped})
        lst.field_config = cfg
        lst.save(update_fields=['field_config'])

        for i, (key, ftype, dep, extra) in enumerate(items):
            f = fields.get(key)
            if f is None:
                continue
            f.parent_field_key = list_key
            f.section = section
            f.display_order = first + i
            if ftype:
                f.field_type = ftype
            if dep is None:
                f.depends_on_field_key, f.depends_on_value = None, None
            elif dep is not KEEP:
                f.depends_on_field_key, f.depends_on_value = dep
            if key == type_key:
                f.field_label = TYPE_LABEL
            cfg = dict(f.field_config or {})
            for k in _CONFIG_KEYS:
                cfg.pop(k, None)
            cfg.update(extra)
            f.field_config = cfg
            f.save()

        FieldTemplateField.objects.filter(template=tmpl, field_key__in=removed).delete()


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')

    befores = {THEFT: _theft_before(), ROBBERY: _robbery_before()}
    for tmpl_name, list_key, *_ in PLANS:
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        for key, (label, ftype, parent, dep_key, dep_val, section, order) in befores[tmpl_name].items():
            f = FieldTemplateField.objects.filter(template=tmpl, field_key=key).first()
            if f is None:
                continue
            if label:
                f.field_label = label
            f.field_type = ftype
            f.parent_field_key = parent
            f.depends_on_field_key, f.depends_on_value = dep_key, dep_val
            f.section = section
            f.display_order = order
            cfg = dict(f.field_config or {})
            for k in _CONFIG_KEYS:
                cfg.pop(k, None)
            f.field_config = cfg
            f.save()
        lst = FieldTemplateField.objects.filter(template=tmpl, field_key=list_key).first()
        if lst is not None:
            cfg = dict(lst.field_config or {})
            for k in _LIST_CONFIG_KEYS:
                cfg.pop(k, None)
            lst.field_config = cfg
            lst.save(update_fields=['field_config'])
        for spec in REMOVED[tmpl_name]:
            spec = dict(spec)
            key = spec.pop('field_key')
            spec.setdefault('field_source', 'custom')
            spec.setdefault('is_required', False)
            FieldTemplateField.objects.get_or_create(template=tmpl, field_key=key, defaults=spec)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes four form-config rows (theft_ornaments, theft_stolen_total_value, rd_ornaments, '
        'rd_ornaments_total_value); on 2026-11-26 no case had a saved value for the Theft or '
        'Robbery / Dacoity templates. Backwards recreates them and restores every moved field.'
    )

    dependencies = [
        ('crimetab', '0202_murder_fsl_report_date'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
