from django.db import migrations

"""
Migration 0252: A.D. Year ends its line (data only)

"AD Form Fields": ad_year (shown once an AD No. is typed) gets field_config
line_end = true, so the Registration Info tab reads AD No. | Year on one line
and IO Name | IO Designation on the next, half each. Before an AD No. is
typed, AD No., IO Name and IO Designation stay on one line.
Backwards removes the key. Idempotent.
"""

TEMPLATE_NAME = 'AD Form Fields'
KEY = 'ad_year'


def _set(apps, value):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for f in FieldTemplateField.objects.filter(template__template_name=TEMPLATE_NAME, field_key=KEY):
        cfg = dict(f.field_config or {})
        if value:
            cfg['line_end'] = True
        else:
            cfg.pop('line_end', None)
        f.field_config = cfg
        f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _set(apps, True)


def backwards(apps, schema_editor):
    _set(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0251_ad_investigation_subtabs'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
