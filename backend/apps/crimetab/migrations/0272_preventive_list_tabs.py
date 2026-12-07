import json

from django.db import migrations

"""
Migration 0272: Preventive list tabs - My Cases, All Cases, Other Preventive (data only)

module_settings preventive / list_tabs: the extra tabs of the Preventive list and their rules.

  My Cases          cases the logged-in officer is on (assigned officer / creator, or named
                    as the IO / registered by in the case)
  All Cases         every Preventive case of the officer's police station
  Other Preventive  the cases added from the Preventive tab (Add Case)

Backwards removes the row. Idempotent.
"""

LIST_TABS = {
    'tabs': [
        {'key': 'my_cases', 'label': 'My Cases', 'rule': 'involved'},
        {'key': 'all_cases', 'label': 'All Cases', 'rule': 'station'},
        {'key': 'other_preventive', 'label': 'Other Preventive', 'rule': 'standalone'},
    ],
    'involved': {
        'uid_columns': ['assigned_officer_uid', 'created_by'],
        'name_columns': ['assigned_officer'],
        'name_keys': ['io_name', 'ioName', 'registered_by_name', 'registeredByName'],
    },
}


def forwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.update_or_create(
        module_key='preventive', setting_key='list_tabs',
        defaults={'setting_value': json.dumps(LIST_TABS, ensure_ascii=False)})


def backwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.filter(module_key='preventive', setting_key='list_tabs').delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds / removes one module_settings row (preventive.list_tabs); no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0271_rti_reminders_stay_listed'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
