import json

from django.db import migrations

"""
Migration 0278: the Preventive tab's Summary screen, Excel and PDF (data only)

module_settings preventive / config gets `summary`: titles, button texts, messages, file names,
the statuses that count as done, and the columns (order, label, width) of the table.
Backwards removes the key. Idempotent.
"""

SUMMARY = {
    'button': 'Summary',
    'excel': 'Excel',
    'pdf': 'PDF',
    'title': 'Preventive — Action Summary',
    'total': '{count} Total',
    'empty': 'No Preventive cases found',
    'remind': 'Remind to IO',
    'excel_done': 'Preventive cases exported to Excel successfully.',
    'excel_empty': 'No Preventive cases to export.',
    'excel_file': 'Preventive_Summary.csv',
    'pdf_file': 'Preventive_Summary.pdf',
    'done_statuses': ['done'],
    'columns': [
        {'key': 'sr_no', 'label': 'Sr. No.', 'width': 65, 'center': True},
        {'key': 'accused_name', 'label': 'Accused Name', 'flex': 1.5},
        {'key': 'cr_no', 'label': 'CR No.', 'flex': 1.0},
        {'key': 'section_act', 'label': 'Section/Act', 'flex': 1.4},
        {'key': 'category', 'label': 'Head', 'flex': 1.1},
        {'key': 'arrest_date', 'label': 'Arrest Date', 'flex': 1.0},
        {'key': 'preventive_section_act', 'label': 'Preventive Section Act', 'flex': 1.4},
        {'key': 'preventive_no', 'label': 'Preventive No.', 'flex': 0.9},
        {'key': 'io_name', 'label': 'IO Name', 'flex': 1.3},
        {'key': 'status', 'label': 'Status', 'width': 135, 'center': True},
        {'key': 'remind', 'label': 'Remind to IO', 'width': 130, 'center': True},
    ],
}


def _set(apps, value):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    row = ModuleSetting.objects.filter(module_key='preventive', setting_key='config').first()
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    if value is None:
        config.pop('summary', None)
    else:
        config['summary'] = value
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


def forwards(apps, schema_editor):
    _set(apps, SUMMARY)


def backwards(apps, schema_editor):
    _set(apps, None)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds one key inside the preventive / config module_settings row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0277_preventive_all_cases_label'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
