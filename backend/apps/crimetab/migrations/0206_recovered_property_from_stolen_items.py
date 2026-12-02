import importlib

from django.db import migrations

"""
Migration 0206: Recovered Property comes from the stolen items (data only)

Theft and Robbery / Dacoity: recovery is recorded on each stolen item, so the
Recovered Property register lists every stolen item by itself (no Add
button) and the officer ticks Recovered and fills the recovery details.

The recovery fields are fields of the stolen property list (parent_field_key =
the list) with field_config part "recovery"; the list's field_config names the
section ("recovery_section"), the tick ("recovered_field") and the item's name
("name_field"). DynamicRepeatingGroupWidget draws them under the stolen items.

Recovery columns: Recovered (tick), Recovery Date, Recovered From, Recovered
Value (₹) (recovery_value, summed), Returned to Owner (tick), Handed Over To.

Theft: its Recovered Property Details fields move onto the items
(theft_recovered_date, theft_recovered_from, theft_return_to_owner as a tick,
theft_who_gave_it); theft_recovered and theft_recovered_value are new;
theft_recovered_property_name (a dropdown of the stolen names) is removed.
Robbery / Dacoity: the separate Recovered Property list (rd_recovered_props,
rd_recovered_name, rd_recovered_description) is removed, rd_recovered_value
moves onto the items, the other recovery fields are new.
On 2026-11-27 no case had any saved value for either template.

Backwards puts the fields back as 0205 left them. Idempotent.
"""

M0203 = importlib.import_module('apps.crimetab.migrations.0203_stolen_property_one_line_per_type')
THEFT, ROBBERY = M0203.THEFT, M0203.ROBBERY

SECTION_TITLE = 'Recovered Property'
PART = {'part': 'recovery'}

# key: (label, field_type, extra field_config)
THEFT_RECOVERY = [
    ('theft_recovered', 'Recovered', 'checkbox', {}),
    ('theft_recovered_date', 'Recovery Date', 'date', {}),
    ('theft_recovered_from', 'Recovered From', 'text', {}),
    ('theft_recovered_value', 'Recovered Value (₹)', 'number', {'recovery_value': True}),
    ('theft_return_to_owner', 'Returned to Owner', 'checkbox', {}),
    ('theft_who_gave_it', 'Handed Over To', 'text', {}),
]
ROBBERY_RECOVERY = [
    ('rd_recovered', 'Recovered', 'checkbox', {}),
    ('rd_recovered_date', 'Recovery Date', 'date', {}),
    ('rd_recovered_from', 'Recovered From', 'text', {}),
    ('rd_recovered_value', 'Recovered Value (₹)', 'number', {'recovery_value': True}),
    ('rd_returned_to_owner', 'Returned to Owner', 'checkbox', {}),
    ('rd_handed_over_to', 'Handed Over To', 'text', {}),
]

# template: (list, list section, name field, first order, recovery fields, removed)
PLANS = {
    THEFT: (M0203.T_LIST, M0203.T_SEC, 'theft_stolen_name', 2090, THEFT_RECOVERY,
            ['theft_recovered_property_name']),
    ROBBERY: (M0203.R_LIST, M0203.R_SEC, 'rd_stolen_name', 2040, ROBBERY_RECOVERY,
              ['rd_recovered_props', 'rd_recovered_name', 'rd_recovered_description']),
}
_LIST_KEYS = ('recovery_section', 'recovered_field', 'name_field')

# ── as 0205 left them (for backwards) ─────────────────────────────────────
_TR = 'Recovered Property Details'
_RR = 'Recovered Property List'
BEFORE = {
    THEFT: {
        # key: (label, type, parent, section, order, options_source)
        'theft_recovered_property_name': ('1. Recovered Property Name', 'dropdown', None, _TR, 2088,
                                          'rows:theft_stolen_props.theft_stolen_name'),
        'theft_recovered_date': ('2. Recovered Date', 'date', None, _TR, 2089, None),
        'theft_recovered_from': ('3. Recovered From', 'text', None, _TR, 2090, None),
        'theft_return_to_owner': ('4. Return to Owner', 'radio', None, _TR, 2091,
                                  '/api/options/yes_no/'),
        'theft_who_gave_it': ('5. Who Gave It To?', 'text', None, _TR, 2092, None),
    },
    ROBBERY: {
        'rd_recovered_props': ('Recovered Property', 'repeating_group', '', _RR, 2060, None),
        'rd_recovered_name': ('1. Name of Property', 'text', 'rd_recovered_props', _RR, 2061, None),
        'rd_recovered_description': ('2. Description / Markings', 'text', 'rd_recovered_props',
                                     _RR, 2062, None),
        'rd_recovered_value': ('3. Estimated Value (₹)', 'number', 'rd_recovered_props', _RR, 2063,
                               None),
    },
}
NEW_KEYS = {THEFT: ['theft_recovered', 'theft_recovered_value'],
            ROBBERY: ['rd_recovered', 'rd_recovered_date', 'rd_recovered_from',
                      'rd_returned_to_owner', 'rd_handed_over_to']}


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')

    for tmpl_name, (lst, section, name_key, first, recovery, removed) in PLANS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        lst_f = FieldTemplateField.objects.filter(template=tmpl, field_key=lst).first()
        if lst_f is None:
            continue
        FieldTemplateField.objects.filter(template=tmpl, field_key__in=removed).delete()
        for i, (key, label, ftype, extra) in enumerate(recovery):
            f, _ = FieldTemplateField.objects.get_or_create(
                template=tmpl, field_key=key,
                defaults={'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                          'is_required': False, 'section': section, 'display_order': first + i,
                          'parent_field_key': lst},
            )
            f.field_label, f.field_type, f.is_required = label, ftype, False
            f.section, f.display_order, f.parent_field_key = section, first + i, lst
            f.depends_on_field_key = f.depends_on_value = f.options_source = None
            f.field_config = {**PART, **extra}
            f.save()
        cfg = dict(lst_f.field_config or {})
        cfg.update({'recovery_section': SECTION_TITLE, 'recovered_field': recovery[0][0],
                    'name_field': name_key})
        lst_f.field_config = cfg
        lst_f.save(update_fields=['field_config'])


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')

    for tmpl_name, (lst, *_rest) in PLANS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        FieldTemplateField.objects.filter(template=tmpl, field_key__in=NEW_KEYS[tmpl_name]).delete()
        for key, (label, ftype, parent, section, order, opts) in BEFORE[tmpl_name].items():
            f, _ = FieldTemplateField.objects.get_or_create(
                template=tmpl, field_key=key,
                defaults={'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                          'is_required': False, 'section': section, 'display_order': order},
            )
            f.field_label, f.field_type, f.parent_field_key = label, ftype, parent
            f.section, f.display_order, f.options_source = section, order, opts
            f.field_config = {}
            f.save()
        lst_f = FieldTemplateField.objects.filter(template=tmpl, field_key=lst).first()
        if lst_f is not None:
            cfg = dict(lst_f.field_config or {})
            for k in _LIST_KEYS:
                cfg.pop(k, None)
            lst_f.field_config = cfg
            lst_f.save(update_fields=['field_config'])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes four form-config rows (theft_recovered_property_name, rd_recovered_props, '
        'rd_recovered_name, rd_recovered_description); on 2026-11-27 no case had a saved value '
        'for either template. Backwards recreates them as 0205 left them.'
    )

    dependencies = [
        ('crimetab', '0205_stolen_property_metal_dropdown'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
