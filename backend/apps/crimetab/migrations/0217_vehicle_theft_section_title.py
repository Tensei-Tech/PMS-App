from django.db import migrations

"""
Migration 0217: "D. Vehicle Theft" tab renamed "Vehicle Theft" (data only)

Two/Four Wheeler Theft ("Vehicle Theft Extra Fields", 0109): the section of
its nine fields is now "Vehicle Theft". The form shows them three per line.
Answers are keyed by field, not by section, so saved values are unaffected.
Backwards puts the old name back. Idempotent.
"""

TEMPLATE_NAME = 'Vehicle Theft Extra Fields'
OLD, NEW = 'D. Vehicle Theft', 'Vehicle Theft'


def _rename(apps, old, new):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    FieldTemplateField.objects.filter(
        template__template_name=TEMPLATE_NAME, section=old).update(section=new)


def forwards(apps, schema_editor):
    _rename(apps, OLD, NEW)


def backwards(apps, schema_editor):
    _rename(apps, NEW, OLD)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0216_hbt_stolen_property_like_theft'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
