import importlib

from django.db import migrations

"""
Migration 0205: stolen property Metal dropdown (data only)

Theft and Robbery / Dacoity stolen property lists (one line per item, 0203):
- The Gold / Silver / Platinum checkboxes are removed. "Metal of Ornament"
  becomes the item's "Metal" dropdown, right after Name of Property:
  Theft: Gold / Silver / Platinum / Other (new options group stolen_property_metals);
  Robbery / Dacoity keeps its own list (robbery_ornament_metals).
- "Other Metal" (Theft theft_other_precious_metal, Robbery rd_ornament_metal_other)
  shows when Metal is Other. Robbery's second "Other Metal Name" box
  (rd_other_metal_name) is removed.
On 2026-11-27 no case had any saved value for either template.

Nothing is required since 0204. Backwards puts the fields back as 0204 left them. Idempotent.
"""

M0203 = importlib.import_module('apps.crimetab.migrations.0203_stolen_property_one_line_per_type')

THEFT, ROBBERY = M0203.THEFT, M0203.ROBBERY
T_LIST, R_LIST = M0203.T_LIST, M0203.R_LIST

METAL_GROUP = 'stolen_property_metals'
METALS = ['Gold', 'Silver', 'Platinum', 'Other']

# template: (list, first order, metal key, metal options, other-metal key, removed keys)
PLANS = {
    THEFT: (T_LIST, 2003, 'theft_ornament_metal', f'/api/options/{METAL_GROUP}/',
            'theft_other_precious_metal', ['theft_gold', 'theft_silver', 'theft_platinum']),
    ROBBERY: (R_LIST, 2011, 'rd_ornament_metal', '/api/options/robbery_ornament_metals/',
              'rd_ornament_metal_other',
              ['rd_gold', 'rd_silver', 'rd_platinum', 'rd_other_metal_name']),
}

# Line order: Name, Metal, Name of Ornament, Other Metal, Value
ORDER = {
    THEFT: ['theft_types', 'theft_type_other', 'theft_stolen_name', 'theft_ornament_metal',
            'theft_ornament_name', 'theft_other_precious_metal', 'theft_ornament_value'],
    ROBBERY: ['rd_property_types', 'rd_property_type_other', 'rd_stolen_name', 'rd_ornament_metal',
              'rd_ornament_name', 'rd_ornament_metal_other', 'rd_ornament_value'],
}

# As 0203 left them (for backwards)
BEFORE = {
    THEFT: {
        'theft_ornament_metal': ('Metal of Ornament', 'text', None),
        'theft_other_precious_metal': ('Other Precious Metal Name (Type)', 'text', None),
    },
    ROBBERY: {
        'rd_ornament_metal': ('2. Metal of Ornament', 'dropdown', '/api/options/robbery_ornament_metals/'),
        'rd_ornament_metal_other': ('Other Metal (type)', 'text', None),
    },
}
REMOVED_LABELS = {
    'theft_gold': 'Gold', 'theft_silver': 'Silver', 'theft_platinum': 'Platinum',
    'rd_gold': 'Gold', 'rd_silver': 'Silver', 'rd_platinum': 'Platinum',
    'rd_other_metal_name': 'Other Metal Name (type)',
}


def _items(tmpl_name):
    return M0203.THEFT_ITEM if tmpl_name == THEFT else M0203.ROBBERY_ITEM


def _reorder(FieldTemplateField, tmpl, tmpl_name, first, keys_first):
    """Numbers the list's fields: keys_first, then 0203's order for the rest."""
    rest = [k for k, *_ in _items(tmpl_name) if k not in keys_first]
    fields = {f.field_key: f for f in FieldTemplateField.objects.filter(template=tmpl)}
    order = 0
    for key in keys_first + rest:
        f = fields.get(key)
        if f is None:
            continue
        if f.display_order != first + order:
            f.display_order = first + order
            f.save(update_fields=['display_order'])
        order += 1


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    OptionValue = apps.get_model('crimetab', 'OptionValue')

    for i, value in enumerate(METALS, 1):
        OptionValue.objects.get_or_create(
            option_group=METAL_GROUP, option_value=value,
            defaults={'display_order': i * 10, 'is_active': True},
        )

    for tmpl_name, (lst, first, metal, metal_opts, other, removed) in PLANS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        FieldTemplateField.objects.filter(template=tmpl, field_key__in=removed).delete()
        FieldTemplateField.objects.filter(template=tmpl, field_key=metal).update(
            field_label='Metal', field_type='dropdown', options_source=metal_opts)
        FieldTemplateField.objects.filter(template=tmpl, field_key=other).update(
            field_label='Other Metal', depends_on_field_key=metal, depends_on_value='Other')
        _reorder(FieldTemplateField, tmpl, tmpl_name, first, ORDER[tmpl_name])


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')

    for tmpl_name, (lst, first, metal, _, other, removed) in PLANS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        type_key = M0203.T_TYPE if tmpl_name == THEFT else M0203.R_TYPE
        show = M0203.T_A if tmpl_name == THEFT else M0203.R_JEWEL
        section = M0203.T_SEC if tmpl_name == THEFT else M0203.R_SEC
        for key, (label, ftype, opts) in BEFORE[tmpl_name].items():
            FieldTemplateField.objects.filter(template=tmpl, field_key=key).update(
                field_label=label, field_type=ftype, options_source=opts)
        # Other Metal: Theft's waited for the type, Robbery's for Metal = Other
        if tmpl_name == THEFT:
            FieldTemplateField.objects.filter(template=tmpl, field_key=other).update(
                depends_on_field_key=type_key, depends_on_value=show)
        for key in removed:
            FieldTemplateField.objects.get_or_create(
                template=tmpl, field_key=key,
                defaults={
                    'field_label': REMOVED_LABELS[key], 'field_source': 'custom',
                    'field_type': 'text' if key == 'rd_other_metal_name' else 'checkbox',
                    'is_required': False, 'section': section, 'display_order': first,
                    'depends_on_field_key': type_key, 'depends_on_value': show,
                    'parent_field_key': lst, 'field_config': {},
                },
            )
        _reorder(FieldTemplateField, tmpl, tmpl_name, first, [])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes seven form-config rows (Theft and Robbery Gold / Silver / Platinum checkboxes, '
        'Robbery rd_other_metal_name); on 2026-11-27 no case had a saved value for either '
        'template. Backwards recreates them as 0203 left them.'
    )

    dependencies = [
        ('crimetab', '0204_robbery_dacoity_fields_optional'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
