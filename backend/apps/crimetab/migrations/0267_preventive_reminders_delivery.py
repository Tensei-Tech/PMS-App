import json

from django.db import migrations

"""
Migration 0267: Preventive reminders reach the officer's notification screen (data only)

preventive / reminder_config: the reminders get their own notification category
("preventive_reminder", apart from the NAFIS / POCSO "reminder" rows), the section label
and the bell banner of the notification screen, and poll_seconds: how often the app asks
the backend for new reminders, so a reminder shows without reopening the screen.
Backwards puts the earlier category back and removes the other keys. Idempotent.
"""

ADDED = {
    'category': 'preventive_reminder',
    'tab_label': 'Preventive Reminders',
    'banner': '{count} Preventive reminder(s)',
    'poll_seconds': 30,
}
EARLIER_CATEGORY = 'reminder'


def _row(apps):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    return ModuleSetting.objects.filter(module_key='preventive', setting_key='reminder_config').first()


def forwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    config.update(ADDED)
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


def backwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    for key in ('tab_label', 'banner', 'poll_seconds'):
        config.pop(key, None)
    config['category'] = EARLIER_CATEGORY
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only edits keys inside the preventive / reminder_config module_settings row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0266_preventive_reminder_io_name_keys'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
