from django.db import migrations

"""
Migration 0271: RTI manual reminders stay listed and arrive without reopening (data only)

module_settings rti:
  reminder_poll_seconds         how often the app asks for new reminders (30)
  manual_reminder_visible_days  how many days a "Remind" reminder stays listed while the
                                application is unanswered (30); reading it clears the bell only
Backwards removes both rows. Idempotent.
"""

ROWS = {'reminder_poll_seconds': '30', 'manual_reminder_visible_days': '30'}


def forwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    for key, value in ROWS.items():
        ModuleSetting.objects.update_or_create(
            module_key='rti', setting_key=key, defaults={'setting_value': value})


def backwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.filter(module_key='rti', setting_key__in=list(ROWS)).delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds / removes two module_settings rows (rti.reminder_poll_seconds, '
        'rti.manual_reminder_visible_days); no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0270_preventive_status_badge'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
