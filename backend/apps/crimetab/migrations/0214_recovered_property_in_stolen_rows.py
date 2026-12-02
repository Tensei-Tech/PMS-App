import importlib

from django.db import migrations

"""
Migration 0214: Recovered Property inside the stolen property list (data only)

Each stolen item now records its recovery in its own line: a Status column
("Mark recovered" / "Recovered") and, once recovered, a Recovery details panel
under the line (Recovery Date, Recovered From, Recovered Value, Returned to
Owner, Handed Over To). The type header shows "Recovered 1 of 2 · ₹…".

So the separate Recovered Property view of 0207 goes: theft_recovered_view and
rd_recovered_view are removed. They saved nothing (the answers have always
been on the stolen items, 0206), so no data is lost.

Backwards puts the two views back as 0207 made them. Idempotent.
"""

M0207 = importlib.import_module('apps.crimetab.migrations.0207_recovered_property_own_section')


def forwards(apps, schema_editor):
    M0207.backwards(apps, schema_editor)


def backwards(apps, schema_editor):
    M0207.forwards(apps, schema_editor)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes two form-config rows (theft_recovered_view, rd_recovered_view): views '
        'with no fields or values of their own; the recovery answers stay on the stolen '
        'items. Backwards recreates them.'
    )

    dependencies = [
        ('crimetab', '0213_robbery_injured_no_pan'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
