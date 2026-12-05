from django.db import migrations

"""
Migration 0268: "PM Report" tick renamed "PM Report Received" (data only)

On the Post Mortem card of Murder, Dacoity, Robbery, Riot and Unlawful
Assembly (case_pm_report) and of A.D. (ad_pm_report).

Backwards puts back "PM Report". Idempotent.
"""

KEYS = ['case_pm_report', 'ad_pm_report']
OLD = 'PM Report'
NEW = 'PM Report Received'


def forwards(apps, schema_editor):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    F.objects.filter(field_key__in=KEYS, field_label=OLD).update(field_label=NEW)


def backwards(apps, schema_editor):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    F.objects.filter(field_key__in=KEYS, field_label=NEW).update(field_label=OLD)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0267_post_mortem_one_line'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
