from django.db import migrations

"""
Migration 0248: on Robbery / Dacoity Cash items Total fills itself in as
note value × count (data only)

- Total (rd_cash_total) gets field_config product_of: [rd_stolen_name,
  rd_cash_note_count]. DynamicRepeatingGroupWidget fills it in once the
  Cash box holds a note (e.g. "₹5") and Count of Notes a plain number
  (e.g. "2"): ₹5 × 2 = "₹10". If either holds something else (a typed
  "USD 100", "80 notes"), Total is left as typed. It can be typed over.
- Count of Notes (rd_cash_note_count) asks for a plain number: its label
  "2. Count of Notes (e.g. 500 × 80 notes, 200 × 50 notes)" becomes
  "Count of Notes (e.g. 80)" (the example is the grey hint in the box).
Saved values are unchanged. Backwards removes product_of and puts the old
label back. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
TOTAL = 'rd_cash_total'
COUNT = 'rd_cash_note_count'
NAME = 'rd_stolen_name'
OLD_COUNT_LABEL = '2. Count of Notes (e.g. 500 × 80 notes, 200 × 50 notes)'
NEW_COUNT_LABEL = 'Count of Notes (e.g. 80)'


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    q = FieldTemplateField.objects.filter(template__template_name=TEMPLATE)
    total = q.filter(field_key=TOTAL).first()
    if total is not None:
        cfg = dict(total.field_config or {})
        if add:
            cfg['product_of'] = [NAME, COUNT]
        else:
            cfg.pop('product_of', None)
        total.field_config = cfg
        total.save(update_fields=['field_config'])
    q.filter(field_key=COUNT).update(field_label=NEW_COUNT_LABEL if add else OLD_COUNT_LABEL)


def forwards(apps, schema_editor):
    _apply(apps, True)


def backwards(apps, schema_editor):
    _apply(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0247_robbery_cash_note_picker'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
