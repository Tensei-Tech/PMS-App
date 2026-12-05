from django.db import migrations

"""
Migration 0235: on Robbery / Dacoity House / Building Materials items the
name box is a material picker (data only)

Robbery / Dacoity stolen property list: the item's name box (rd_stolen_name)
gets a field_config type_pickers entry for the "House / Building Materials"
type (as 0231 did for Mobile and Electronic Instrument): a dropdown of Sand,
Bricks, Cement, Tiles and Iron bar, two to a line (one pick, saved as the
material), and "Other (type)", which opens a box to type any material
(saved as typed). The label stays "Name of Property". Other types keep
their pickers. Backwards removes only this entry. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_stolen_name'
BUILDING = 'House / Building Materials'
MATERIALS = ['Sand', 'Bricks', 'Cement', 'Tiles', 'Iron bar']
PICKER = {
    'choices': MATERIALS,
    'other': True,
    'other_label': 'Other (type)',
    'other_hint': 'Type the material (e.g. Wooden door)',
}


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    pickers = dict(cfg.get('type_pickers') or {})
    if add:
        pickers[BUILDING] = PICKER
    else:
        pickers.pop(BUILDING, None)
    if pickers:
        cfg['type_pickers'] = pickers
    else:
        cfg.pop('type_pickers', None)
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _apply(apps, True)


def backwards(apps, schema_editor):
    _apply(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0234_robbery_electronic_five_items'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
