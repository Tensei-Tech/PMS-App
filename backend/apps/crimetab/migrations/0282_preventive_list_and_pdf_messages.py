import json

from django.db import migrations

"""
Migration 0282: the last Preventive screen texts (data only)

module_settings preventive / config gets, inside its list, card and summary blocks, the empty
list's buttons, the load error, the case PDF's messages and the summary PDF's page number.
Backwards removes these keys. Idempotent.
"""

ADDED = {
    'list': {
        'register': 'Register',
        'clear_filters': 'Clear Filters',
        'error_title': 'Unable to load records',
        'retry': 'Retry',
    },
    'card': {
        'pdf_generating': 'Generating case PDF report...',
        'pdf_failed': 'Failed to generate PDF report.',
    },
    'summary': {
        'pdf_page': 'Page {page} of {pages}',
    },
}


def _update(apps, change):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    row = ModuleSetting.objects.filter(module_key='preventive', setting_key='config').first()
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    for block, values in ADDED.items():
        change(config.setdefault(block, {}), values)
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


def forwards(apps, schema_editor):
    _update(apps, lambda block, values: block.update(values))


def backwards(apps, schema_editor):
    _update(apps, lambda block, values: [block.pop(key, None) for key in values])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds keys inside the preventive / config module_settings row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0281_preventive_remaining_texts'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
