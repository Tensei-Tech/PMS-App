from django.db import migrations

"""
Migration 0224: a stolen item's recovery is Total or Partial; no
Recovered Value box (data only)

Theft, Robbery / Dacoity and HBT stolen property lists (the Recovered box's
dropdown, DynamicRepeatingGroupWidget):
- Recovered Value (theft_recovered_value, rd_recovered_value,
  hbt_recovered_value) is removed.
- New "Recovered" (<prefix>_recovery_extent, dropdown Total / Partial,
  options group recovery_extents, field_config part: recovery, extent: true):
  drawn as two ticks, "Totally recovered" / "Partially recovered"; ticking
  one hides the other. A Total recovery counts the item's stolen value as
  recovered; a Partial one counts nothing.
On 2026-11-30 no case had a saved value for any of these lists' recovery
fields. Backwards removes the new field and puts Recovered Value back as it
was. Idempotent.
"""

EXTENT_GROUP = 'recovery_extents'
EXTENTS = ['Total', 'Partial']
EXTENT_OPTIONS = f'/api/options/{EXTENT_GROUP}/'
EXTENT_LABEL = 'Recovered'
EXTENT_CONFIG = {'part': 'recovery', 'extent': True}
VALUE_LABEL = 'Recovered Value (₹)'
VALUE_CONFIG = {'part': 'recovery', 'recovery_value': True}

# template: (list, section, removed value key, value order, new extent key)
PLANS = {
    'Property / Theft Extra Template': (
        'theft_stolen_props', 'Stolen Property Details', 'theft_recovered_value', 2093,
        'theft_recovery_extent'),
    'Robbery / Dacoity Extra Fields': (
        'rd_stolen_props', 'Stolen Property List', 'rd_recovered_value', 2043,
        'rd_recovery_extent'),
    'HBT Extra Fields': (
        'hbt_stolen_props', 'Stolen Property List', 'hbt_recovered_value', 28,
        'hbt_recovery_extent'),
}


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    OptionValue = apps.get_model('crimetab', 'OptionValue')

    for i, value in enumerate(EXTENTS, 1):
        OptionValue.objects.get_or_create(
            option_group=EXTENT_GROUP, option_value=value,
            defaults={'display_order': i * 10, 'is_active': True})

    for tmpl_name, (lst, section, value_key, order, extent_key) in PLANS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        FieldTemplateField.objects.filter(template=tmpl, field_key=value_key).delete()
        f, _ = FieldTemplateField.objects.get_or_create(
            template=tmpl, field_key=extent_key,
            defaults={'field_source': 'custom', 'field_type': 'dropdown', 'is_required': False})
        f.field_label = EXTENT_LABEL
        f.field_type = 'dropdown'
        f.options_source = EXTENT_OPTIONS
        f.is_required = False
        f.section = section
        f.display_order = order          # where Recovered Value was
        f.parent_field_key = lst
        f.depends_on_field_key = f.depends_on_value = None
        f.field_config = dict(EXTENT_CONFIG)
        f.save()


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, (lst, section, value_key, order, extent_key) in PLANS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        FieldTemplateField.objects.filter(template=tmpl, field_key=extent_key).delete()
        FieldTemplateField.objects.get_or_create(
            template=tmpl, field_key=value_key,
            defaults={'field_label': VALUE_LABEL, 'field_source': 'custom',
                      'field_type': 'number', 'is_required': False, 'section': section,
                      'display_order': order, 'parent_field_key': lst,
                      'field_config': dict(VALUE_CONFIG)})


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes three form-config rows (Recovered Value of the Theft, Robbery / Dacoity and '
        'HBT stolen lists); on 2026-11-30 no case had a saved value for them. Backwards '
        'recreates them.'
    )

    dependencies = [
        ('crimetab', '0223_stolen_property_value_label'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
