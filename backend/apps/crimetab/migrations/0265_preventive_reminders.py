import json

from django.db import migrations

"""
Migration 0265: Preventive reminders to the Investigating Officer (data only)

module_settings preventive / reminder_config: when and how a pending Preventive case
reminds its IO (like the NAFIS reminders): the milestone days, the daily start, the
texts of the scheduled and of the manual ("Remind" button) reminder, and the replies
of the button. The preventive / config row also gets the button label (texts.remind),
so the list shows the Remind button. Backwards removes both. Idempotent.
"""

REMINDER_CONFIG = {
    'milestone_days': [15, 20, 25, 30],
    'daily_after_days': 30,
    'category': 'reminder',
    'default_officer_label': 'Investigating Officer',
    'urgency_milestone': 'Day {days} Milestone Reminder',
    'urgency_daily': 'Overdue Daily Reminder ({days} days elapsed)',
    'title': 'Preventive Reminder ({urgency}): CR No {crime_no}',
    'message': ('This Preventive case registered at {station} has passed {days} days. '
                'Please complete the preventive action (Preventive No. and Date) immediately.'),
    'manual_title': 'Action Required: Preventive Pending for {crime_no}',
    'manual_message': ('Please complete the preventive action (Preventive No. and Date) for case '
                       '{crime_no} registered at {station}. Reminder from {sender}.'),
    'manual_sent_message': 'Reminder sent to {officer} for case {crime_no}.',
    'manual_no_officer_message': 'No officer is assigned to this preventive case.',
    'manual_done_message': 'The preventive action is already completed for this case, so no reminder is sent.',
    'not_found_message': 'Preventive case not found.',
    'audit_message': 'Preventive Reminder sent to IO for case {crime_no}',
}
REMIND_TEXT = {'remind': 'Remind'}


def forwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.update_or_create(
        module_key='preventive', setting_key='reminder_config',
        defaults={'setting_value': json.dumps(REMINDER_CONFIG, ensure_ascii=False)})
    row = ModuleSetting.objects.filter(module_key='preventive', setting_key='config').first()
    if row is not None and row.setting_value:
        config = json.loads(row.setting_value)
        texts = config.get('texts') or {}
        texts.update(REMIND_TEXT)
        config['texts'] = texts
        row.setting_value = json.dumps(config, ensure_ascii=False)
        row.save(update_fields=['setting_value'])


def backwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.filter(module_key='preventive', setting_key='reminder_config').delete()
    row = ModuleSetting.objects.filter(module_key='preventive', setting_key='config').first()
    if row is not None and row.setting_value:
        config = json.loads(row.setting_value)
        for key in REMIND_TEXT:
            (config.get('texts') or {}).pop(key, None)
        row.setting_value = json.dumps(config, ensure_ascii=False)
        row.save(update_fields=['setting_value'])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds / removes one module_settings row (preventive.reminder_config) and one key inside '
        'the preventive / config row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0264_preventive_list_hides_investigating_officer'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
