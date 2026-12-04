import importlib

from django.db import migrations

"""
Migration 0264: Crime Against Women DNA questions step by step (data only)

"CAW - DNA, Post-Mortem & FSL" of "Crime Against Women Extra Fields" (0115):
for the victim and for the accused, the DNA sample, Sent to FSL and Report
Received are drawn as three steps on one line (field_config 'step'). The two
FSL steps get a date field (<field key>_date). Labels, saved answers and what
opens on DNA = Yes are unchanged.

Backwards removes the steps and deletes the date fields with their answers.
Idempotent.
"""

TEMPLATE_NAME = 'Crime Against Women Extra Fields'
SECTION = 'CAW - DNA, Post-Mortem & FSL'

STEPS = {
    'caw_victim_dna': {'step': 1, 'step_label': 'DNA sample taken', 'step_title': 'Victim'},
    'caw_victim_fsl_sent': {'step': 2, 'step_label': 'Sent to FSL', 'with_date': True},
    'caw_victim_fsl_report': {'step': 3, 'step_label': 'Report received', 'with_date': True},
    'caw_accused_dna': {'step': 1, 'step_label': 'DNA sample taken', 'step_title': 'Accused'},
    'caw_accused_fsl_sent': {'step': 2, 'step_label': 'Sent to FSL', 'with_date': True},
    'caw_accused_fsl_report': {'step': 3, 'step_label': 'Report received', 'with_date': True},
}
DATED = [key for key, config in STEPS.items() if config.get('with_date')]

_each_schema = importlib.import_module(
    'apps.crimetab.migrations.0167_ad_yes_no_to_checkboxes'
)._each_schema


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for key, config in STEPS.items():
        field = FieldTemplateField.objects.filter(
            template__template_name=TEMPLATE_NAME, field_key=key).first()
        if field is None:
            continue
        field.field_config = dict(config)
        field.save(update_fields=['field_config'])
        if key in DATED:
            FieldTemplateField.objects.update_or_create(
                template_id=field.template_id, field_key=f'{key}_date',
                defaults={
                    'field_label': f'{field.field_label} Date', 'field_source': 'custom',
                    'field_type': 'date', 'is_required': False, 'section': SECTION,
                    'display_order': field.display_order + 1, 'options_source': None,
                    'parent_field_key': None, 'depends_on_field_key': key,
                    'depends_on_value': 'Yes', 'field_config': {},
                },
            )


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    CaseExtraFieldValue = apps.get_model('crimetab', 'CaseExtraFieldValue')
    fields = FieldTemplateField.objects.filter(template__template_name=TEMPLATE_NAME)
    fields.filter(field_key__in=STEPS).update(field_config=None)

    ids = list(fields.filter(field_key__in=[f'{k}_date' for k in DATED])
               .values_list('field_def_id', flat=True))
    if ids:
        _each_schema(schema_editor, lambda: CaseExtraFieldValue.objects.filter(
            field_def_id__in=ids).delete())
        # A plain delete would look for case_extra_field_values in the public
        # schema, where it does not exist, so the rows are deleted directly
        qs = FieldTemplateField.objects.filter(field_def_id__in=ids)
        qs._raw_delete(qs.db)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Forwards deletes nothing. Backwards deletes the four date fields this '
        'migration adds, with their saved answers; no other case data.'
    )

    dependencies = [
        ('crimetab', '0263_caw_postmortem_dates'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
