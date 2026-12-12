from django.db import migrations

"""
Migration 0284: no Preventive tab in Prohibition (data only)

The "Preventive" section of "Prohibition Extra Fields" (Section 93 of
Prohibition Act, Section 93 Date) leaves the form: both fields move to
"Prohibition Extra Fields (old)" (0283), which no category uses, so the
answers already saved stay in case_extra_field_values.

Backwards moves them back. Idempotent.
"""

TEMPLATE_NAME = 'Prohibition Extra Fields'
OLD_TEMPLATE_NAME = 'Prohibition Extra Fields (old)'
KEYS = ['proh_section_93', 'proh_section_93_date']


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    old, _ = FieldTemplate.objects.get_or_create(
        template_name=OLD_TEMPLATE_NAME, defaults={'store_values_in_table': True})
    FieldTemplateField.objects.filter(template=tmpl, field_key__in=KEYS).update(template=old)


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    old = FieldTemplate.objects.filter(template_name=OLD_TEMPLATE_NAME).first()
    if tmpl is None or old is None:
        return
    FieldTemplateField.objects.filter(template=old, field_key__in=KEYS).update(template=tmpl)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0283_prohibition_liquor_row'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
