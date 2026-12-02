import importlib

from django.db import migrations

"""
Migration 0211: Robbery / Dacoity Deceased Person without Aadhaar and PAN (data only)

- The Deceased Person card no longer asks for Aadhaar (rd_deceased_aadhaar)
  or PAN (rd_deceased_pan): both fields are removed. On 2026-11-27 no case
  had a saved value for either.
- The card now reads, four per line: Name, Age, Gender, Mobile / Occupation,
  Religion, Caste, Address / Postmortem, Report Sent, Viscera Sent to FSL,
  FSL Report Received (each tick with its date & time). Address is one
  column again (no card_span).

Backwards recreates both fields, the 0210 order and Address's three columns.
Idempotent.
"""

M0210 = importlib.import_module('apps.crimetab.migrations.0210_robbery_person_ticks_with_dates')

TEMPLATE = M0210.TEMPLATE
DECEASED = M0210.DECEASED
ADDRESS = M0210.ADDRESS
REMOVED = {
    'rd_deceased_aadhaar': ('Aadhaar', 'aadhaar'),
    'rd_deceased_pan': ('PAN', 'text'),
}
ORDER = [
    'rd_deceased_name', 'rd_deceased_age', 'rd_deceased_gender', 'rd_deceased_mobile',
    'rd_deceased_occupation', 'rd_deceased_religion', 'rd_deceased_caste', 'rd_deceased_address',
    'rd_postmortem', 'rd_postmortem_date', 'rd_pm_report_sent', 'rd_pm_report_sent_date',
    'rd_viscera_fsl', 'rd_viscera_fsl_date', 'rd_fsl_report', 'rd_fsl_report_date',
]


def _number(q, keys):
    for i, key in enumerate(keys):
        q.filter(field_key=key).update(display_order=2091 + i)


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    q = FieldTemplateField.objects.filter(template__template_name=TEMPLATE)
    q.filter(field_key__in=list(REMOVED)).delete()
    _number(q, ORDER)
    a = q.filter(field_key=ADDRESS).first()
    if a is not None:
        cfg = dict(a.field_config or {})
        cfg.pop('card_span', None)
        a.field_config = cfg
        a.save(update_fields=['field_config'])


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    q = FieldTemplateField.objects.filter(template__template_name=TEMPLATE)
    lst = q.filter(field_key=DECEASED).first()
    if lst is None:
        return
    for key, (label, ftype) in REMOVED.items():
        FieldTemplateField.objects.get_or_create(
            template_id=lst.template_id, field_key=key,
            defaults={'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                      'is_required': False, 'section': lst.section, 'display_order': 2091,
                      'parent_field_key': DECEASED, 'field_config': {}},
        )
    _number(q, M0210.DECEASED_ORDER)
    a = q.filter(field_key=ADDRESS).first()
    if a is not None:
        cfg = dict(a.field_config or {})
        cfg['card_span'] = M0210.ADDRESS_SPAN
        a.field_config = cfg
        a.save(update_fields=['field_config'])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes two form-config rows (rd_deceased_aadhaar, rd_deceased_pan); on 2026-11-27 '
        'no case had a saved value for either. Backwards recreates them.'
    )

    dependencies = [
        ('crimetab', '0210_robbery_person_ticks_with_dates'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
