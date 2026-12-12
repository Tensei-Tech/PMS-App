import json

from django.db import migrations

"""
Migration 0266: the Preventive reminder follows the case's IO Name field (data only)

preventive / reminder_config gets io_name_keys: the case keys that hold the IO Name
answer. The reminder goes to the officer named there (so editing the IO Name moves the
reminder), and falls back to the case's assigned officer. Backwards removes the key.
Idempotent.
"""

IO_NAME_KEYS = ['io_name', 'ioName']


def _row(apps):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    return ModuleSetting.objects.filter(module_key='preventive', setting_key='reminder_config').first()


def forwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    config['io_name_keys'] = IO_NAME_KEYS
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


def backwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    config.pop('io_name_keys', None)
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds one key inside the preventive / reminder_config module_settings row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0265_preventive_reminders'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
