import importlib

from django.db import migrations

"""
Migration 0263: Crime Against Women Post-Mortem boxes with their date (data only)

"CAW - DNA, Post-Mortem & FSL" of "Crime Against Women Extra Fields" (0115):
Post-Mortem, Post-Mortem Report, Viscera to FSL and Viscera FSL Report are
drawn as one tick box each, four on a line, with a new date field
(<field key>_date) inside. The ticks are still saved as Yes / No and still
open on Post-Mortem = Yes. The DNA fields are unchanged.

Backwards puts the labels back and deletes the date fields with their
answers. Idempotent.
"""

TEMPLATE_NAME = 'Crime Against Women Extra Fields'
SECTION = 'CAW - DNA, Post-Mortem & FSL'

# field key: (label before, label after)
TICKS = {
    'caw_postmortem': ('Post-Mortem', 'Post-Mortem'),
    'caw_pm_report_received': ('Post-Mortem Report Received', 'Post-Mortem Report'),
    'caw_viscera_fsl_sent': ('Viscera Sent to FSL', 'Viscera to FSL'),
    'caw_viscera_fsl_report': ('Viscera FSL Report Received', 'Viscera FSL Report'),
}

_each_schema = importlib.import_module(
    'apps.crimetab.migrations.0167_ad_yes_no_to_checkboxes'
)._each_schema


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for key, (_old, label) in TICKS.items():
        tick = FieldTemplateField.objects.filter(
            template__template_name=TEMPLATE_NAME, field_key=key).first()
        if tick is None:
            continue
        tick.field_label = label
        tick.field_config = {'with_date': True}
        tick.save(update_fields=['field_label', 'field_config'])
        FieldTemplateField.objects.update_or_create(
            template_id=tick.template_id, field_key=f'{key}_date',
            defaults={
                'field_label': f'{label} Date', 'field_source': 'custom', 'field_type': 'date',
                'is_required': False, 'section': SECTION,
                'display_order': tick.display_order + 1, 'options_source': None,
                'parent_field_key': None, 'depends_on_field_key': key,
                'depends_on_value': 'Yes', 'field_config': {},
            },
        )


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    CaseExtraFieldValue = apps.get_model('crimetab', 'CaseExtraFieldValue')
    fields = FieldTemplateField.objects.filter(template__template_name=TEMPLATE_NAME)
    for key, (label, _new) in TICKS.items():
        fields.filter(field_key=key).update(field_label=label, field_config=None)

    ids = list(fields.filter(field_key__in=[f'{k}_date' for k in TICKS])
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
        ('crimetab', '0262_caw_statements_card'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
