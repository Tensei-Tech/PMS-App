import re

from django.db import migrations

"""
Migration 0285: Gambling field names without numbers (data only)

"Gambling Extra Fields" (0149) put a running number in front of the field
names of "A. House / Property Owner Details" (1. Name ... 10. Address) and
"B. Search / Property Details" (11. ... 14.). The form shows the names
without them: "Name", "Age", ..., "Address Proof / Search Details".

Backwards puts the numbers back, in display order. Idempotent.
"""

TEMPLATE_NAME = 'Gambling Extra Fields'
SECTIONS = ['A. House / Property Owner Details', 'B. Search / Property Details']
NUMBER = re.compile(r'^\d+\.\s*')


def _fields(apps):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    return FieldTemplateField.objects.filter(
        template__template_name=TEMPLATE_NAME, section__in=SECTIONS
    ).order_by('display_order')


def forwards(apps, schema_editor):
    for f in _fields(apps):
        label = NUMBER.sub('', f.field_label or '')
        if label != f.field_label:
            f.field_label = label
            f.save(update_fields=['field_label'])


def backwards(apps, schema_editor):
    for i, f in enumerate(_fields(apps), 1):
        label = f'{i}. {NUMBER.sub("", f.field_label or "")}'
        if label != f.field_label:
            f.field_label = label
            f.save(update_fields=['field_label'])


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0284_prohibition_no_preventive'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
