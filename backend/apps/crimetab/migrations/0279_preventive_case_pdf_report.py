import json

from django.db import migrations

"""
Migration 0279: what a Preventive case's PDF holds (data only)

module_settings preventive / pdf_report: the subtitle, and the sections of the report with
their labels and the saved keys each value is read from. Only these are printed (the report
has the same look as the Murder case report). Backwards removes the row. Idempotent.
"""


def row(label, *keys, **extra):
    return dict({'label': label, 'keys': list(keys)}, **extra)


CONFIG = {
    'subtitle': 'Preventive Case Report · CR No. {cr} · Station: {station}',
    # more entries than this in a list are printed one line each, to keep the report short
    'max_detailed_items': 4,
    'sections': [
        {'title': 'Case Details', 'rows': [
            row('CR Number', 'crimeNo', record='case_number'),
            row('Category', 'crimeCategory', record='sub_category'),
            row('Registration Date', 'regDate', 'registration_date', 'reg_date', record='incident_date'),
            row('Case Status', status=True),
        ]},
        {'title': 'Acts & Sections', 'charges': True, 'rows': [
            row('Section', 'selectedSections', 'otherSections'),
            row('Act', 'act'),
        ]},
        {'title': 'Accused', 'item_label': 'Accused {n}', 'persons_role': 'accused',
         'lists': ['accusedList', 'accused'], 'identity': ['name'], 'fields': [
             row('Name', 'name', 'accusedName', 'person_name'),
             row('Age', 'age'),
             row('Gender', 'gender'),
             row('Mobile', 'mobile'),
             row('Address', 'address'),
             row('Action Type', 'actionType'),
             row('Bond Taken', 'bondTaken'),
             row('Bond Details', 'bondDetails'),
         ]},
        {'title': 'Arrest', 'item_label': 'Arrest {n}', 'lists': ['arrests', 'arrest_records'],
         'identity': ['arrested_person_name', 'name', 'person_name'], 'fields': [
             row('Name', 'arrested_person_name', 'name', 'person_name'),
             row('Arrest Date & Time', 'arrest_datetime'),
         ]},
        {'title': 'Preventive Action', 'item_label': 'Preventive Action {n}',
         'lists': ['preventive_actions', 'preventive_action_items', 'preventiveActions'],
         'identity': ['accusedName', 'name', 'person_name', 'action', 'action_type'], 'fields': [
             row('Accused Name', 'accusedName', 'person_name', 'name'),
             row('Preventive Section Act', 'action', 'action_type'),
             row('Preventive No.', 'preventiveNumber', 'preventive_number'),
             row('Outward No.', 'outwardNumber', 'outward_number'),
             row('Action Date', 'actionDate', 'action_date'),
             row('Bond Date', 'bondDate', 'bond_date'),
             row('Bond Cancellation Date', 'bondCancellationDate', 'bond_cancellation_date'),
         ],
         # used when no action entry exists (the Preventive form's single number and date)
         'rows': [
             row('Preventive Section Act', 'preventiveSectionAct', 'preventiveSecAct', 'preventive_action_type'),
             row('Preventive No.', 'preventiveNo', 'preventive_no'),
             row('Outward No.', 'outwardNo', 'preventive_outward_no'),
             row('Preventive Date', 'preventiveDate', 'preventive_date', 'preventive_action_date'),
         ]},
        {'title': 'Officer', 'rows': [
            row('IO Name', 'ioName', 'io_name', record='assigned_officer'),
            row('IO Designation', 'ioDesig', 'io_designation'),
        ]},
        {'title': 'Remarks', 'rows': [
            row('Risk Flag', 'riskFlag'),
            row('Remarks', 'remarks'),
        ]},
    ],
}


def forwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.update_or_create(
        module_key='preventive', setting_key='pdf_report',
        defaults={'setting_value': json.dumps(CONFIG, ensure_ascii=False)},
    )


def backwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.filter(module_key='preventive', setting_key='pdf_report').delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds the preventive / pdf_report module_settings row (backwards removes just that row); '
        'no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0278_preventive_summary_config'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
