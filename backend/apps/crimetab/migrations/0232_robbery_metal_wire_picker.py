from django.db import migrations

"""
Migration 0232: on Robbery / Dacoity Metal Wire / Cable items the name box
reads "Name of Metal Wire" and is a wire picker (data only)

Robbery / Dacoity stolen property list: the item's name box (rd_stolen_name)
gets, for the "Metal Wire / Cable" type,
- a field_config type_labels entry "Name of Metal Wire" (as 0229 did for
  Vehicle), and
- a field_config type_pickers entry (as 0231 did for Mobile and Electronic
  Instrument): a dropdown of the wires below, two to a line (one pick,
  saved as the wire, e.g. "Copper wire"), and "Other (type)", which opens a
  box to type any wire (saved as typed).
The answer stays in the name box. Other types keep their labels and
pickers. Backwards removes only these two entries. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_stolen_name'
WIRE = 'Metal Wire / Cable'
LABEL = 'Name of Metal Wire'
WIRES = [
    'Copper wire',
    'Aluminum wire',
    'Galvanized Iron (GI) wire',
    'Steel wire',
    'Brass wire',
]
PICKER = {
    'choices': WIRES,
    'other': True,
    'other_label': 'Other (type)',
    'other_hint': 'Type the wire (e.g. Fibre optic cable)',
}


def _set(cfg, name, value):
    entries = dict(cfg.get(name) or {})
    if value is None:
        entries.pop(WIRE, None)
    else:
        entries[WIRE] = value
    if entries:
        cfg[name] = entries
    else:
        cfg.pop(name, None)


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    _set(cfg, 'type_labels', LABEL if add else None)
    _set(cfg, 'type_pickers', PICKER if add else None)
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _apply(apps, True)


def backwards(apps, schema_editor):
    _apply(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0231_robbery_electronic_item_picker'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
