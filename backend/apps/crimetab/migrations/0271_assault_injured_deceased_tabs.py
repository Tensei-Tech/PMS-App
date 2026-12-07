from django.db import migrations
from django.db.models import Q

"""
Migration 0271: Assault on Public Servant gets Riot's Injured Details,
Deceased Details, Post Mortem and FSL / CA tabs (data only)

The four tabs are the "Injured and Deceased Persons" template (0265), shared
by Murder, Dacoity, Robbery, Riot and Unlawful Assembly. It is linked to
Assault on Public Servant too, so the tabs are the same everywhere. Assault's
own "Injured Person Details" (Hurt Extra Fields) is unchanged. Backwards
unlinks it. Idempotent.
"""

TEMPLATE_NAME = 'Injured and Deceased Persons'
CATEGORY_CODE = '111'
CATEGORY_NAME = 'Assault on Public Servant'


def _assault(apps):
    CaseCategory = apps.get_model('crimetab', 'CaseCategory')
    return CaseCategory.objects.filter(
        Q(category_code=CATEGORY_CODE) | Q(category_name__iexact=CATEGORY_NAME))


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    CategoryFieldTemplate = apps.get_model('crimetab', 'CategoryFieldTemplate')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    for cat in _assault(apps):
        CategoryFieldTemplate.objects.get_or_create(category=cat, template=tmpl)


def backwards(apps, schema_editor):
    CategoryFieldTemplate = apps.get_model('crimetab', 'CategoryFieldTemplate')
    CategoryFieldTemplate.objects.filter(category__in=_assault(apps),
                                         template__template_name=TEMPLATE_NAME).delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Backwards deletes only the link between Assault on Public Servant and the '
        'Injured and Deceased Persons template; the template, its fields and answers stay.'
    )

    dependencies = [
        ('crimetab', '0270_assault_no_non_applicant'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
