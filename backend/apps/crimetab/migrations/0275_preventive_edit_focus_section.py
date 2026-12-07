import json

from django.db import migrations

"""
Migration 0275: editing a case from the Preventive list opens only its Preventive Action section (data only)

module_settings preventive / config -> edit_focus_section: the section of the case form that the
Preventive list's Edit opens; every other section stays out of reach.

Backwards removes the key. Idempotent.
"""

FOCUS = 'Preventive Action'


def _row(apps):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    return ModuleSetting.objects.filter(module_key='preventive', setting_key='config').first()


def forwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    config['edit_focus_section'] = FOCUS
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


def backwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    config.pop('edit_focus_section', None)
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds one key inside the preventive / config module_settings row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0274_preventive_status_label_pending_action'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
