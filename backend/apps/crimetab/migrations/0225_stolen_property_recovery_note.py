from django.db import migrations

"""
Migration 0225: what was recovered, typed under the Totally / Partially
recovered tick (data only)

Theft, Robbery / Dacoity and HBT stolen property lists: new text
<prefix>_recovery_note ("Recovered Details", field_config part: recovery,
extent_note: true). DynamicRepeatingGroupWidget opens it under the
Totally / Partially recovered tick once one is ticked, and empties it when
the tick is taken off. Optional. Backwards removes it. Idempotent.
"""

LABEL = 'Recovered Details'
CONFIG = {'part': 'recovery', 'extent_note': True}

# template: (list, section, new key, order: right after Total / Partial)
PLANS = {
    'Property / Theft Extra Template': (
        'theft_stolen_props', 'Stolen Property Details', 'theft_recovery_note', 2093),
    'Robbery / Dacoity Extra Fields': (
        'rd_stolen_props', 'Stolen Property List', 'rd_recovery_note', 2043),
    'HBT Extra Fields': (
        'hbt_stolen_props', 'Stolen Property List', 'hbt_recovery_note', 28),
}


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, (lst, section, key, order) in PLANS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        f, _ = FieldTemplateField.objects.get_or_create(
            template=tmpl, field_key=key,
            defaults={'field_source': 'custom', 'field_type': 'text', 'is_required': False})
        f.field_label = LABEL
        f.field_type = 'text'
        f.is_required = False
        f.section = section
        f.display_order = order
        f.parent_field_key = lst
        f.depends_on_field_key = f.depends_on_value = None
        f.options_source = None
        f.field_config = dict(CONFIG)
        f.save()


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, (_lst, _sec, key, _order) in PLANS.items():
        FieldTemplateField.objects.filter(
            template__template_name=tmpl_name, field_key=key).delete()


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0224_stolen_property_recovery_extent'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
