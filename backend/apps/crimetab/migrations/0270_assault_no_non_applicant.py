from django.db import migrations
from django.db.models import Q

"""
Migration 0270 (Assault): Assault on Public Servant no longer shows the
"Non-Applicant Details" tab (data only)

The tab comes from the "Non-Applicant Details" template linked to the case
type by 0145. Only the link is removed; the template and its fields stay, so
backwards just links it again. No case had a saved non-applicant answer on
2026-12-05. (The NC form's own Non Applicant section is separate: unchanged.)
Idempotent.
"""

TEMPLATE_NAME = 'Non-Applicant Details'
CATEGORY_CODE = '111'
CATEGORY_NAME = 'Assault on Public Servant'


def _assault(apps):
    CaseCategory = apps.get_model('crimetab', 'CaseCategory')
    return CaseCategory.objects.filter(
        Q(category_code=CATEGORY_CODE) | Q(category_name__iexact=CATEGORY_NAME))


def forwards(apps, schema_editor):
    CategoryFieldTemplate = apps.get_model('crimetab', 'CategoryFieldTemplate')
    CategoryFieldTemplate.objects.filter(category__in=_assault(apps),
                                         template__template_name=TEMPLATE_NAME).delete()


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    CategoryFieldTemplate = apps.get_model('crimetab', 'CategoryFieldTemplate')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    for cat in _assault(apps):
        CategoryFieldTemplate.objects.get_or_create(category=cat, template=tmpl)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes only the link between Assault on Public Servant and the Non-Applicant '
        'Details template (the template and its fields stay); no case had a saved '
        'non-applicant answer on 2026-12-05. Backwards links it again.'
    )

    dependencies = [
        ('crimetab', '0269_religion_list_everywhere'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
