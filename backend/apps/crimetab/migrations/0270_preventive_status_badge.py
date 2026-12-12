import json

from django.db import migrations

"""
Migration 0270: the number of accused still without an action on the In Progress status (data only)

preventive / status_config gets badge_statuses: the statuses that show, at the top right
corner, how many accused do not have a preventive action yet (3 accused, 1 done = 2).
Backwards removes the key. Idempotent.
"""


def _row(apps):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    return ModuleSetting.objects.filter(module_key='preventive', setting_key='status_config').first()


def forwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    config['badge_statuses'] = ['in_progress']
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


def backwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    config.pop('badge_statuses', None)
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds one key inside the preventive / status_config module_settings row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0269_preventive_status_config'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
