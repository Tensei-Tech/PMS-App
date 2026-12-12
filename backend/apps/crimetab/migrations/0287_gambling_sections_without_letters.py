from django.db import migrations

"""
Migration 0287: Gambling tab names without letters (data only)

The sections of "Gambling Extra Fields" lose their "A." / "B.":
"A. House / Property Owner Details" -> "House / Property Owner Details",
"B. Search / Property Details" -> "Search / Property Details".

Backwards puts the letters back. Idempotent.
"""

TEMPLATE_NAME = 'Gambling Extra Fields'
RENAMES = [
    ('A. House / Property Owner Details', 'House / Property Owner Details'),
    ('B. Search / Property Details', 'Search / Property Details'),
]


def _rename(apps, pairs):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for old, new in pairs:
        FieldTemplateField.objects.filter(
            template__template_name=TEMPLATE_NAME, section=old).update(section=new)


def forwards(apps, schema_editor):
    _rename(apps, RENAMES)


def backwards(apps, schema_editor):
    _rename(apps, [(new, old) for old, new in RENAMES])


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0286_gambling_search_warrant_line'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
