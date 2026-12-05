from django.db import migrations

"""
Migration 0255: Attempt to Murder Inquest / Exhumation Panchanama are ticks
with their date & time inside (data only)

"Attempt to Murder Extra Fields" (0142): atm_inquest_panchanama and
atm_exhumation_panchanama were Yes / No questions with their date & time as
a separate box below. They become checkboxes, and their date & time fields
(atm_inquest_datetime, atm_exhumation_datetime) open on the tick
(depends_on_value cleared), so the form draws the date & time inside the
tick, like Spot Panchanama (DynamicSectionCard: a panchanama tick fills its
own datetime field). A ticked box is saved as "Yes", as the old answer was,
so no saved value changes; on 2026-12-01 none was saved.

Backwards puts the Yes / No questions back. Idempotent.
"""

TEMPLATE_NAME = 'Attempt to Murder Extra Fields'
TICKS = {
    'atm_inquest_panchanama': 'atm_inquest_datetime',
    'atm_exhumation_panchanama': 'atm_exhumation_datetime',
}
YES_NO = '/api/options/yes_no/'
YES = 'Yes'


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    fields = FieldTemplateField.objects.filter(template__template_name=TEMPLATE_NAME)
    fields.filter(field_key__in=list(TICKS)).update(field_type='checkbox', options_source=None)
    fields.filter(field_key__in=list(TICKS.values())).update(depends_on_value=None)


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    fields = FieldTemplateField.objects.filter(template__template_name=TEMPLATE_NAME)
    fields.filter(field_key__in=list(TICKS)).update(field_type='radio', options_source=YES_NO)
    fields.filter(field_key__in=list(TICKS.values())).update(depends_on_value=YES)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0254_attempt_to_murder_injured_persons_list'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
