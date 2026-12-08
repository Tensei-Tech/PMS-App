from django.db import migrations
from django.db.models import Q

"""
Migration 0280: Dacoity and Robbery: no "Cause of Death" either (data only)

Same as 0279 for Murder: "Cause of Death" and "Other Cause" in the shared
Post Mortem card are hidden on Dacoity and Robbery with
category_field_overrides. Riot and Unlawful Assembly keep them. Saved answers
stay. Backwards shows them again. Idempotent.
"""

CATEGORIES = {'103': 'Dacoity', '104': 'Robbery'}
KEYS = ('case_cause_of_death', 'case_cause_of_death_other')


def _categories(apps):
    q = Q(category_code__in=CATEGORIES)
    for name in CATEGORIES.values():
        q |= Q(category_name__iexact=name)
    return apps.get_model('crimetab', 'CaseCategory').objects.filter(q)


def forwards(apps, schema_editor):
    Override = apps.get_model('crimetab', 'CategoryFieldOverride')
    for cat in _categories(apps):
        for key in KEYS:
            Override.objects.update_or_create(category=cat, field_key=key, defaults={'is_visible': False})


def backwards(apps, schema_editor):
    apps.get_model('crimetab', 'CategoryFieldOverride').objects.filter(
        category__in=_categories(apps), field_key__in=KEYS).delete()


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0279_murder_no_cause_of_death'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
