from django.db import migrations

"""
Migration 0237: on Robbery / Dacoity Religious / Antique Property items the
name box is an item picker (data only)

Robbery / Dacoity stolen property list: the item's name box (rd_stolen_name)
gets a field_config type_pickers entry for the "Religious / Antique
Property" type (as 0235 did for House / Building Materials): a simple list
of Donation box and Statue (one pick, saved as the item), and "Other
(type)", which opens a box to type any item (saved as typed). The label
stays "Name of Property". Other types keep their pickers. Backwards removes
only this entry. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_stolen_name'
RELIGIOUS = 'Religious / Antique Property'
ITEMS = ['Donation box', 'Statue']
PICKER = {
    'choices': ITEMS,
    'other': True,
    'other_label': 'Other (type)',
    'other_hint': 'Type the item (e.g. Temple bell)',
}


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    pickers = dict(cfg.get('type_pickers') or {})
    if add:
        pickers[RELIGIOUS] = PICKER
    else:
        pickers.pop(RELIGIOUS, None)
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
        ('crimetab', '0236_stolen_property_animal_words'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
