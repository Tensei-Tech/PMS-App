from django.db import migrations

"""
Migration 0246: on Robbery / Dacoity Cash items Count of Notes comes before
Total (data only)

The two Cash boxes swap places: Count of Notes (rd_cash_note_count) moves
from display_order 2027 to 2026 and Total (rd_cash_total) from 2026 to
2027, so a Cash line reads Cash, Count of Notes, Total, Recovered,
Returned. Labels and saved values are unchanged. Backwards swaps them back.
Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
NOTES, TOTAL = 'rd_cash_note_count', 'rd_cash_total'


def _orders(apps, notes, total):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    q = FieldTemplateField.objects.filter(template__template_name=TEMPLATE)
    q.filter(field_key=NOTES).update(display_order=notes)
    q.filter(field_key=TOTAL).update(display_order=total)


def forwards(apps, schema_editor):
    _orders(apps, 2026, 2027)


def backwards(apps, schema_editor):
    _orders(apps, 2027, 2026)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0245_robbery_cash_total_label'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
