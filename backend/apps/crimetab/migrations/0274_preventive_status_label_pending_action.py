import json

from django.db import migrations

"""
Migration 0274: the Preventive "in progress" status is worded "Pending Action" (data only)

module_settings preventive / status_config -> labels.in_progress. Backwards restores "In Progress".
Idempotent.
"""


def _set(apps, text):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    row = ModuleSetting.objects.filter(module_key='preventive', setting_key='status_config').first()
    if not row:
        return
    value = row.setting_value
    data = json.loads(value) if isinstance(value, str) else dict(value or {})
    data.setdefault('labels', {})['in_progress'] = text
    row.setting_value = json.dumps(data, ensure_ascii=False)
    row.save()


def forwards(apps, schema_editor):
    _set(apps, 'Pending Action')


def backwards(apps, schema_editor):
    _set(apps, 'In Progress')


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only edits one wording in the preventive.status_config module_settings row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0273_preventive_list_tab_icons'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
