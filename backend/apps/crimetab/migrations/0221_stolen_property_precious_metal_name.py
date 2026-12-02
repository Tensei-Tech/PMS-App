from django.db import migrations

"""
Migration 0221: Precious Metal stolen items in Robbery / Dacoity and HBT, as
0220 did for Theft (data only)

- "Robbery / Dacoity Extra Fields": rd_ornament_name ("1. Name of Ornament")
  is removed.
- Robbery / Dacoity (rd_stolen_name) and "HBT Extra Fields" (hbt_stolen_name):
  the item's name box is labelled "Name of Property / Ornaments" on
  Precious Metal / Jewellery rows (field_config type_labels, read by
  DynamicRepeatingGroupWidget); other types keep "Name of Property".
On 2026-11-30 no case had a saved value for rd_ornament_name. Backwards puts
the field back as it was and drops type_labels. Idempotent.
"""

ROBBERY = 'Robbery / Dacoity Extra Fields'
HBT = 'HBT Extra Fields'
PRECIOUS = 'Precious Metal / Jewellery'
TYPE_LABELS = {PRECIOUS: 'Name of Property / Ornaments'}

# template: name-box key
NAME_KEYS = {ROBBERY: 'rd_stolen_name', HBT: 'hbt_stolen_name'}
REMOVED_KEY = 'rd_ornament_name'          # Robbery / Dacoity only

# As it was before 0221 (for backwards)
REMOVED_ROW = {
    'field_label': '1. Name of Ornament', 'field_source': 'custom', 'field_type': 'text',
    'is_required': False, 'section': 'Stolen Property List', 'display_order': 2015,
    'parent_field_key': 'rd_stolen_props', 'depends_on_field_key': 'rd_property_types',
    'depends_on_value': 'Precious Metal / Jewellery|Any Metal (Copper / Iron / Scrap)|'
                        'Diamond and Precious Stone',
    'options_source': None, 'field_config': {},
}


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, name_key in NAME_KEYS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        if tmpl_name == ROBBERY:
            FieldTemplateField.objects.filter(template=tmpl, field_key=REMOVED_KEY).delete()
        name = FieldTemplateField.objects.filter(template=tmpl, field_key=name_key).first()
        if name is not None:
            name.field_config = {**(name.field_config or {}), 'type_labels': dict(TYPE_LABELS)}
            name.save(update_fields=['field_config'])


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, name_key in NAME_KEYS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        if tmpl_name == ROBBERY:
            FieldTemplateField.objects.get_or_create(template=tmpl, field_key=REMOVED_KEY,
                                                     defaults=dict(REMOVED_ROW))
        name = FieldTemplateField.objects.filter(template=tmpl, field_key=name_key).first()
        if name is not None and 'type_labels' in (name.field_config or {}):
            name.field_config = {k: v for k, v in name.field_config.items() if k != 'type_labels'}
            name.save(update_fields=['field_config'])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes one form-config row (Robbery / Dacoity rd_ornament_name); on 2026-11-30 no '
        'case had a saved value for it. Backwards recreates it as it was.'
    )

    dependencies = [
        ('crimetab', '0220_theft_precious_metal_no_ornament_name'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
