import importlib

from django.db import migrations

"""
Migration 0253: Attempt to Murder has no Post-Mortem & FSL fields (data)

The twelve "Post-Mortem & FSL" fields of "Attempt to Murder Extra Fields"
(0142; FSL Report label from 0201) are deleted, so the Attempt to Murder form
no longer has them, nor its Post-Mortem & FSL tab.

Saved answers go with them: in every state schema the case_extra_field_values
rows of these fields are deleted (and the keys taken out of any Attempt to
Murder case JSON) before the fields. On 2026-12-01 one answer was saved, in
the maharashtra schema.

Backwards recreates the twelve fields as 0142 / 0201 made them; deleted
answers do not come back. Idempotent.
"""

TEMPLATE_NAME = 'Attempt to Murder Extra Fields'
KEYS = [
    'atm_postmortem', 'atm_postmortem_date', 'atm_postmortem_time',
    'atm_pm_report_sent', 'atm_pm_report_sent_date', 'atm_pm_report_sent_time',
    'atm_viscera_fsl', 'atm_viscera_fsl_date', 'atm_viscera_fsl_time',
    'atm_fsl_report', 'atm_fsl_report_date', 'atm_fsl_report_time',
]

_each_schema = importlib.import_module(
    'apps.crimetab.migrations.0167_ad_yes_no_to_checkboxes'
)._each_schema


def _drop_answers(apps, field_ids):
    CaseExtraFieldValue = apps.get_model('crimetab', 'CaseExtraFieldValue')
    CaseRecord = apps.get_model('cases', 'CaseRecord')
    CaseExtraFieldValue.objects.filter(field_def_id__in=field_ids).delete()
    for case in CaseRecord.objects.filter(sub_category__iexact='Attempt to Murder'):
        extra = dict(case.extra_fields or {})
        changed = False
        for key in KEYS:
            if key in extra:
                extra.pop(key)
                changed = True
        if changed:
            case.extra_fields = extra
            case.save(update_fields=['extra_fields'])


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    fields = FieldTemplateField.objects.filter(
        template__template_name=TEMPLATE_NAME, field_key__in=KEYS)
    field_ids = list(fields.values_list('field_def_id', flat=True))
    if not field_ids:
        return
    _each_schema(schema_editor, lambda: _drop_answers(apps, field_ids))
    # The answers (case_extra_field_values, in each state schema) are gone
    # now; a plain delete would look for that table in the public schema,
    # where it does not exist, so the rows are deleted directly
    qs = FieldTemplateField.objects.filter(field_def_id__in=field_ids)
    qs._raw_delete(qs.db)


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    m0142 = importlib.import_module('apps.crimetab.migrations.0142_attempt_to_murder_extra_fields')
    m0201 = importlib.import_module('apps.crimetab.migrations.0201_fsl_report_received_label')
    for label, key, ftype, section, order, parent_k, parent_v, opt_src, grp in m0142.FIELDS:
        if key not in KEYS:
            continue
        if key == 'atm_fsl_report':
            label = m0201.NEW
        FieldTemplateField.objects.update_or_create(
            template=tmpl, field_key=key,
            defaults={
                'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                'is_required': False, 'section': section, 'display_order': order,
                'options_source': opt_src, 'depends_on_field_key': parent_k,
                'depends_on_value': parent_v, 'parent_field_key': grp or '',
            },
        )


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0252_ad_year_line_end'),
        ('cases', '0006_caserecord_disposal_date'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
