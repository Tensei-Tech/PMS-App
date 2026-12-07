import json

from django.db import migrations

"""
Migration 0264: the Preventive list does not show the Investigating Officer (data only)

The preventive / config module_settings row gets list_hidden_columns:
["investigating_officer"]; the Preventive list card leaves out the columns named there.
Backwards removes the key. Idempotent.
"""

HIDDEN = ['investigating_officer']


def _row(apps):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    return ModuleSetting.objects.filter(module_key='preventive', setting_key='config').first()


def forwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    config['list_hidden_columns'] = HIDDEN
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


def backwards(apps, schema_editor):
    row = _row(apps)
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    config.pop('list_hidden_columns', None)
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds one key inside the preventive / config module_settings row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0263_tadipar_list_card_like_preventive'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
