import json

from django.db import migrations

"""
Migration 0269: the Preventive list status follows the accused (data only)

module_settings preventive / status_config: how a Preventive case's status is worked out
from its accused, and the labels shown.

  done         every accused of the case has a preventive action
  in_progress  some accused have one, some do not
  pending      no accused has one

accused_list_keys / action_list_keys / name_keys / action_entry_fields say where the
case holds its accused, their preventive action entries, the name of each and which answers
make an entry count. Backwards removes the row. Idempotent.
"""

STATUS_CONFIG = {
    'labels': {'done': 'Done', 'in_progress': 'In Progress', 'pending': 'Pending'},
    'accused_list_keys': ['accusedList', 'accused'],
    'action_list_keys': ['preventive_actions', 'preventive_action_items', 'preventiveActions'],
    'name_keys': ['name', 'accusedName', 'person_name'],
    'action_entry_fields': ['action', 'action_type', 'preventive_number', 'preventiveNumber', 'action_date'],
}


def forwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.update_or_create(
        module_key='preventive', setting_key='status_config',
        defaults={'setting_value': json.dumps(STATUS_CONFIG, ensure_ascii=False)})


def backwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.filter(module_key='preventive', setting_key='status_config').delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds / removes one module_settings row (preventive.status_config); no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0268_preventive_reminders_stay_listed'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
