from django.db import migrations

"""
Migration 0239: on Robbery / Dacoity Agricultural Produce items the name box
reads "Agricultural Product" and is an item picker (data only)

Robbery / Dacoity stolen property list: the item's name box (rd_stolen_name)
gets, for the "Agricultural Produce" type,
- a field_config type_labels entry "Agricultural Product" (as 0232 did for
  Metal Wire / Cable), and
- a field_config type_pickers entry: a simple list of Yield, Motor pump,
  Cable and Solar plates (one pick, saved as the item), and "Other (type)",
  which opens a box to type any item (saved as typed).
Other types keep their labels and pickers. Backwards removes only these two
entries. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_stolen_name'
AGRI = 'Agricultural Produce'
LABEL = 'Agricultural Product'
ITEMS = ['Yield', 'Motor pump', 'Cable', 'Solar plates']
PICKER = {
    'choices': ITEMS,
    'other': True,
    'other_label': 'Other (type)',
    'other_hint': 'Type the item (e.g. Sprinkler pipes)',
}


def _set(cfg, name, value):
    entries = dict(cfg.get(name) or {})
    if value is None:
        entries.pop(AGRI, None)
    else:
        entries[AGRI] = value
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
        ('crimetab', '0238_robbery_diamond_no_metal'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
