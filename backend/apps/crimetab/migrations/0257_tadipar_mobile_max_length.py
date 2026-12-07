from django.db import migrations

"""
Migration 0257: Tadipar Mobile Number length comes from the database (data only)

The Tadipar form's `mo_no` field (type mobile) gets field_config
{"max_length": 10}; the app reads the number of digits it accepts from there.
Backwards clears the config. Idempotent.
"""

ANCHOR_KEY = 'externed_name'
MOBILE_KEY = 'mo_no'
LENGTH = 10


def _mobile_fields(apps):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    template_ids = list(
        FieldTemplateField.objects.filter(field_key=ANCHOR_KEY)
        .values_list('template_id', flat=True).distinct())
    return FieldTemplateField.objects.filter(template_id__in=template_ids, field_key=MOBILE_KEY)


def forwards(apps, schema_editor):
    for f in _mobile_fields(apps):
        config = dict(f.field_config or {})
        config['max_length'] = LENGTH
        f.field_config = config
        f.save(update_fields=['field_config'])


def backwards(apps, schema_editor):
    for f in _mobile_fields(apps):
        config = dict(f.field_config or {})
        config.pop('max_length', None)
        f.field_config = config or None
        f.save(update_fields=['field_config'])


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0256_tadipar_form_cleanup'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
