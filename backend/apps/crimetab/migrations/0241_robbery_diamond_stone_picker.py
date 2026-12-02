from django.db import migrations

"""
Migration 0241: on Robbery / Dacoity Diamond and Precious Stone items the
name box is a stone picker (data only)

Robbery / Dacoity stolen property list: the item's name box (rd_stolen_name,
labelled "Diamond and Stone Name" by 0240) gets a field_config type_pickers
entry for the "Diamond and Precious Stone" type (as 0237 did for Religious /
Antique Property): a simple list of Diamond, Ruby, Sapphire and Emerald (one
pick, saved as the stone), and "Other (type)", which opens a box to type any
stone (saved as typed). Other types keep their pickers. Backwards removes
only this entry. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_stolen_name'
DIAMOND = 'Diamond and Precious Stone'
STONES = ['Diamond', 'Ruby', 'Sapphire', 'Emerald']
PICKER = {
    'choices': STONES,
    'other': True,
    'other_label': 'Other (type)',
    'other_hint': 'Type the stone (e.g. Pearl)',
}


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    pickers = dict(cfg.get('type_pickers') or {})
    if add:
        pickers[DIAMOND] = PICKER
    else:
        pickers.pop(DIAMOND, None)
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
        ('crimetab', '0240_robbery_diamond_name_label'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
