import importlib
import re

from django.db import migrations

"""
Migration 0218: Vehicle Theft labels without numbers (data only)

Two/Four Wheeler Theft ("Vehicle Theft Extra Fields", 0109): the "1. " to
"9. " before each label goes, e.g. "1. Vehicle Number" -> "Vehicle Number".
The placeholders ("Enter ...") follow the label. Field keys and saved values
are unchanged. Backwards puts the numbered labels back as 0109 made them.
Idempotent.
"""

M0109 = importlib.import_module('apps.crimetab.migrations.0109_two_four_wheeler_theft_extra_fields')
TEMPLATE_NAME = M0109.TEMPLATE_NAME
NUMBERED = {key: label for label, key, *_ in M0109.FIELDS}
UNNUMBERED = {key: re.sub(r'^\d+\.\s*', '', label) for key, label in NUMBERED.items()}


def _relabel(apps, labels):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for key, label in labels.items():
        FieldTemplateField.objects.filter(
            template__template_name=TEMPLATE_NAME, field_key=key).update(field_label=label)


def forwards(apps, schema_editor):
    _relabel(apps, UNNUMBERED)


def backwards(apps, schema_editor):
    _relabel(apps, NUMBERED)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0217_vehicle_theft_section_title'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
