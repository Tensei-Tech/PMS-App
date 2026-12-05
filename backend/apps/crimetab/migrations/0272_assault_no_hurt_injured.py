from django.db import migrations
from django.db.models import Q

"""
Migration 0272: Assault on Public Servant no longer has the old "Injured Person
Details" tab (data only)

That tab is the "Hurt Extra Fields" template linked by 0145; 0271 gave Assault
Riot's "Injured Details" instead. Only Assault's link is deleted: the Hurt case
type uses the same template, so it and its fields stay. No case had a saved
answer in it on 2026-12-05. Backwards links it again. Idempotent.
"""

TEMPLATE_NAME = 'Hurt Extra Fields'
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
        "Deletes only Assault on Public Servant's link to the Hurt Extra Fields template "
        '(the Hurt case type keeps it, with its fields); no case had a saved answer in it '
        'on 2026-12-05. Backwards links it again.'
    )

    dependencies = [
        ('crimetab', '0271_assault_injured_deceased_tabs'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
