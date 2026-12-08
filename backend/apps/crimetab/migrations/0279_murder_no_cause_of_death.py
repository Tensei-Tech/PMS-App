from django.db import migrations
from django.db.models import Q

"""
Migration 0279: Murder: no "Cause of Death" in the Post Mortem card (data only)

The Post Mortem card comes from "Injured and Deceased Persons" (0265), which
Dacoity, Robbery, Riot and Unlawful Assembly share, so the field is hidden on
Murder only with category_field_overrides; "Other Cause" goes with it. The
fields and any saved answers stay. Backwards shows them again. Idempotent.
"""

MURDER_CODE = '101'
MURDER_NAME = 'Murder'
KEYS = ('case_cause_of_death', 'case_cause_of_death_other')


def _murder(apps):
    return apps.get_model('crimetab', 'CaseCategory').objects.filter(
        Q(category_code=MURDER_CODE) | Q(category_name__iexact=MURDER_NAME))


def forwards(apps, schema_editor):
    Override = apps.get_model('crimetab', 'CategoryFieldOverride')
    for cat in _murder(apps):
        for key in KEYS:
            Override.objects.update_or_create(category=cat, field_key=key, defaults={'is_visible': False})


def backwards(apps, schema_editor):
    apps.get_model('crimetab', 'CategoryFieldOverride').objects.filter(
        category__in=_murder(apps), field_key__in=KEYS).delete()


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0278_victims_no_heading'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
