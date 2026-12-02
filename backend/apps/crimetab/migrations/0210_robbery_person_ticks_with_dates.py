from django.db import migrations

"""
Migration 0210: Robbery / Dacoity person cards, ticks with their date & time (data only)

Design: designs/person_cards_design.png. On the Injured and Deceased Person
cards each Yes / No is a tick shown as the label of its own Date & Time box
(field_config pairs_with on the tick), four per line.

- Ticks: rd_injured_inquest, rd_injured_exhumation, rd_pm_report_sent,
  rd_viscera_fsl and rd_fsl_report become checkboxes (a tick is saved as
  "Yes", so the fields that wait for them still open).
- Deceased date + time pairs become one Date & Time field: the *_date fields
  become datetime ("Postmortem Date & Time" ...), the four *_time fields are
  removed.
- Order of the Deceased card: Name, Age, Gender, Mobile / Aadhaar, PAN,
  Religion, Caste / Occupation, Address (three columns, field_config
  card_span) / Postmortem, Report Sent, Viscera Sent to FSL, FSL Report Received.
On 2026-11-26 no case had any saved value for the Robbery / Dacoity template.

Backwards puts the radios, the date + time pairs, the labels and the order
back as 0209 left them. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
YES_NO = '/api/options/yes_no/'
DECEASED = 'rd_deceased_persons'

TICKS = ['rd_injured_inquest', 'rd_injured_exhumation',
         'rd_pm_report_sent', 'rd_viscera_fsl', 'rd_fsl_report']

# tick: its date & time field
PAIRS = {
    'rd_injured_died': 'rd_injured_death_datetime',
    'rd_injured_inquest': 'rd_injured_inquest_datetime',
    'rd_injured_exhumation': 'rd_injured_exhumation_datetime',
    'rd_postmortem': 'rd_postmortem_date',
    'rd_pm_report_sent': 'rd_pm_report_sent_date',
    'rd_viscera_fsl': 'rd_viscera_fsl_date',
    'rd_fsl_report': 'rd_fsl_report_date',
}

# date field: (new label, old label, old time field, its old label, old order)
DATES = {
    'rd_postmortem_date': ('Postmortem Date & Time', 'Postmortem Date',
                           'rd_postmortem_time', 'Postmortem Time', 2103),
    'rd_pm_report_sent_date': ('Report Sent Date & Time', 'Report Sent Date',
                               'rd_pm_report_sent_time', 'Report Sent Time', 2106),
    'rd_viscera_fsl_date': ('Viscera Sent Date & Time', 'Viscera Sent Date',
                            'rd_viscera_fsl_time', 'Viscera Sent Time', 2109),
    'rd_fsl_report_date': ('FSL Report Date & Time', 'FSL Report Date',
                           'rd_fsl_report_time', 'FSL Report Time', 2112),
}

LABELS = {'rd_pm_report_sent': ('Report Sent', 'Postmortem Report Sent')}

DECEASED_ORDER = [
    'rd_deceased_name', 'rd_deceased_age', 'rd_deceased_gender', 'rd_deceased_mobile',
    'rd_deceased_aadhaar', 'rd_deceased_pan', 'rd_deceased_religion', 'rd_deceased_caste',
    'rd_deceased_occupation', 'rd_deceased_address',
    'rd_postmortem', 'rd_postmortem_date', 'rd_pm_report_sent', 'rd_pm_report_sent_date',
    'rd_viscera_fsl', 'rd_viscera_fsl_date', 'rd_fsl_report', 'rd_fsl_report_date',
]
# As 0209 left them
OLD_ORDER = {
    'rd_deceased_name': 2091, 'rd_deceased_age': 2092, 'rd_deceased_gender': 2093,
    'rd_deceased_occupation': 2094, 'rd_deceased_mobile': 2095, 'rd_deceased_aadhaar': 2096,
    'rd_deceased_pan': 2097, 'rd_deceased_religion': 2098, 'rd_deceased_caste': 2099,
    'rd_postmortem': 2100, 'rd_deceased_address': 2101, 'rd_postmortem_date': 2102,
    'rd_pm_report_sent': 2104, 'rd_pm_report_sent_date': 2105, 'rd_viscera_fsl': 2107,
    'rd_viscera_fsl_date': 2108, 'rd_fsl_report': 2110, 'rd_fsl_report_date': 2111,
}
ADDRESS, ADDRESS_SPAN = 'rd_deceased_address', 3


def _fields(apps):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    return FieldTemplateField, FieldTemplateField.objects.filter(template__template_name=TEMPLATE)


def _set_config(f, **kv):
    cfg = dict(f.field_config or {})
    for k, v in kv.items():
        if v is None:
            cfg.pop(k, None)
        else:
            cfg[k] = v
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    FieldTemplateField, q = _fields(apps)
    q.filter(field_key__in=TICKS).update(field_type='checkbox', options_source=None)
    for key, (new, _old) in LABELS.items():
        q.filter(field_key=key).update(field_label=new)
    for key, (new_label, _ol, time_key, _tl, _to) in DATES.items():
        q.filter(field_key=key).update(field_type='datetime', field_label=new_label)
        q.filter(field_key=time_key).delete()
    for tick, date in PAIRS.items():
        f = q.filter(field_key=tick).first()
        if f is not None:
            _set_config(f, pairs_with=date)
    for i, key in enumerate(DECEASED_ORDER):
        q.filter(field_key=key).update(display_order=2091 + i)
    a = q.filter(field_key=ADDRESS).first()
    if a is not None:
        _set_config(a, card_span=ADDRESS_SPAN)


def backwards(apps, schema_editor):
    FieldTemplateField, q = _fields(apps)
    tmpl_f = q.filter(field_key=DECEASED).first()
    q.filter(field_key__in=TICKS).update(field_type='radio', options_source=YES_NO)
    for key, (_new, old) in LABELS.items():
        q.filter(field_key=key).update(field_label=old)
    for key, (_nl, old_label, time_key, time_label, time_order) in DATES.items():
        d = q.filter(field_key=key).first()
        if d is None:
            continue
        q.filter(field_key=key).update(field_type='date', field_label=old_label)
        if tmpl_f is not None:
            FieldTemplateField.objects.get_or_create(
                template_id=tmpl_f.template_id, field_key=time_key,
                defaults={'field_label': time_label, 'field_source': 'custom',
                          'field_type': 'time', 'is_required': False, 'section': d.section,
                          'display_order': time_order, 'parent_field_key': DECEASED,
                          'depends_on_field_key': d.depends_on_field_key,
                          'depends_on_value': d.depends_on_value, 'field_config': {}},
            )
    for tick in PAIRS:
        f = q.filter(field_key=tick).first()
        if f is not None:
            _set_config(f, pairs_with=None)
    for key, order in OLD_ORDER.items():
        q.filter(field_key=key).update(display_order=order)
    a = q.filter(field_key=ADDRESS).first()
    if a is not None:
        _set_config(a, card_span=None)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes four form-config rows (rd_postmortem_time, rd_pm_report_sent_time, '
        'rd_viscera_fsl_time, rd_fsl_report_time; date and time are now one field); on '
        '2026-11-26 no case had a saved value for the Robbery / Dacoity template. '
        'Backwards recreates them.'
    )

    dependencies = [
        ('crimetab', '0209_robbery_postmortem_checkbox'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
