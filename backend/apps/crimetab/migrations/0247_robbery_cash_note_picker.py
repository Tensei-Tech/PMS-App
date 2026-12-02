from django.db import migrations

"""
Migration 0247: on Robbery / Dacoity Cash items the Cash box is a note
picker (data only)

Robbery / Dacoity stolen property list: the item's name box (rd_stolen_name,
labelled "Cash" by 0244) gets a field_config type_pickers entry for the
Cash type: ₹5, ₹10, ₹20, ₹50, ₹100, ₹200, ₹500, ₹1000 and ₹2000 (one pick,
saved as the note, e.g. "₹500"), and "Other (type)", which opens a box to
type anything else (e.g. "USD 100", coins). DynamicRepeatingGroupWidget
draws it as a small list: two to a line ("columns"), 150 px wide
("panel_width") under the box's left edge, 24 px rows ("row_height").
Other types keep their pickers. Backwards removes only this entry.
Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_stolen_name'
CASH = 'Cash'
NOTES = ['₹5', '₹10', '₹20', '₹50', '₹100', '₹200', '₹500', '₹1000', '₹2000']
PICKER = {
    'choices': NOTES,
    'columns': 2,
    'panel_width': 150,
    'row_height': 24,
    'other': True,
    'other_label': 'Other (type)',
    'other_hint': 'e.g. USD 100',
}


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    pickers = dict(cfg.get('type_pickers') or {})
    if add:
        pickers[CASH] = PICKER
    else:
        pickers.pop(CASH, None)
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
        ('crimetab', '0246_robbery_cash_notes_before_total'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
