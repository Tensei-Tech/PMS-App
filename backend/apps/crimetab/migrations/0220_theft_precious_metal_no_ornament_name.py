from django.db import migrations

"""
Migration 0220: Theft Precious Metal items lose "Name of Ornament" (data only)

"Property / Theft Extra Template" stolen property list (theft_stolen_props):
- theft_ornament_name ("Name of Ornament") is removed.
- The item's name box (theft_stolen_name) is labelled
  "Name of Property / Ornaments" on Precious Metal / Jewellery rows
  (field_config type_labels, read by DynamicRepeatingGroupWidget); other
  types keep "Name of Property".
On 2026-11-30 no case had a saved value for theft_ornament_name. Backwards
puts the field back as 0205 left it and drops type_labels. Idempotent.
"""

TEMPLATE_NAME = 'Property / Theft Extra Template'
REMOVED_KEY = 'theft_ornament_name'
NAME_KEY = 'theft_stolen_name'
PRECIOUS = 'Precious Metal / Jewellery'
TYPE_LABELS = {PRECIOUS: 'Name of Property / Ornaments'}

# As 0205 left it (for backwards)
REMOVED_ROW = {
    'field_label': 'Name of Ornament', 'field_source': 'custom', 'field_type': 'text',
    'is_required': False, 'section': 'Stolen Property Details', 'display_order': 2007,
    'parent_field_key': 'theft_stolen_props', 'depends_on_field_key': 'theft_types',
    'depends_on_value': 'Precious Metal / Jewellery|Any Metal — Copper, Iron, Scrap',
    'options_source': None, 'field_config': {},
}


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    FieldTemplateField.objects.filter(template=tmpl, field_key=REMOVED_KEY).delete()
    name = FieldTemplateField.objects.filter(template=tmpl, field_key=NAME_KEY).first()
    if name is not None:
        name.field_config = {**(name.field_config or {}), 'type_labels': dict(TYPE_LABELS)}
        name.save(update_fields=['field_config'])


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    FieldTemplateField.objects.get_or_create(template=tmpl, field_key=REMOVED_KEY,
                                             defaults=dict(REMOVED_ROW))
    name = FieldTemplateField.objects.filter(template=tmpl, field_key=NAME_KEY).first()
    if name is not None and 'type_labels' in (name.field_config or {}):
        name.field_config = {k: v for k, v in name.field_config.items() if k != 'type_labels'}
        name.save(update_fields=['field_config'])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes one form-config row (Theft theft_ornament_name); on 2026-11-30 no case had a '
        'saved value for it. Backwards recreates it as 0205 left it.'
    )

    dependencies = [
        ('crimetab', '0219_murder_deceased_persons_known_unknown'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
