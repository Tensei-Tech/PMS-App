import json

from django.db import migrations

"""
Migration 0268: a Preventive reminder stays in the notification list (data only)

preventive / reminder_config gets visible_days: how many days back a reminder is listed.
A reminder stays listed while its case is pending (reading it only clears the bell) and
leaves when the case's Preventive No. and Date are filled. Backwards removes the key.
Idempotent.
"""


def _row(apps):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    return ModuleSetting.objects.filter(module_key='preventive', setting_key='reminder_config').first()


def forwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    config['visible_days'] = 30
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


def backwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    config.pop('visible_days', None)
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds one key inside the preventive / reminder_config module_settings row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0267_preventive_reminders_delivery'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
