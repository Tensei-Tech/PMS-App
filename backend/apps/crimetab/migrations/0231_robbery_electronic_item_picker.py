from django.db import migrations

"""
Migration 0231: on Robbery / Dacoity Mobile and Electronic Instrument items
the name box is an item picker (data only)

Robbery / Dacoity stolen property list: the item's name box (rd_stolen_name)
gets a field_config type_pickers entry for the "Mobile and Electronic
Instrument" type, as 0227 did for Cattle / Animal. DynamicRepeatingGroupWidget
draws it as a dropdown of the items below, two to a line (one pick, saved as
the item, e.g. "Laptops"), and "Other (type)", which opens a box to type any
item (saved as typed). The answer stays in the name box, so lists and the
Recovered Property register keep showing it. Backwards removes only this
entry. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_stolen_name'
ELECTRONIC = 'Mobile and Electronic Instrument'
ITEMS = [
    'Smartphones',
    'Laptops',
    'Tablets',
    'Smartwatches',
    'Gaming consoles',
    'Digital cameras',
    'External hard drives and USB flash drives',
    'Portable speakers',
    'TV',
    'GPS navigation units',
]
PICKER = {
    'choices': ITEMS,
    'other': True,
    'other_label': 'Other (type)',
    'other_hint': 'Type the item (e.g. Projector)',
}


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    pickers = dict(cfg.get('type_pickers') or {})
    if add:
        pickers[ELECTRONIC] = PICKER
    else:
        pickers.pop(ELECTRONIC, None)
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
        ('crimetab', '0230_robbery_vehicle_detail_panel'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
