import json

from django.db import migrations

"""
Migration 0277: label of the Preventive list's All Cases tab (data only)

module_settings preventive / list_tabs: the all_cases tab is labelled
"All Cases (Police Station)". Backwards restores "All Cases". Idempotent.
"""


def _set(apps, label):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    row = ModuleSetting.objects.filter(module_key='preventive', setting_key='list_tabs').first()
    if not row:
        return
    value = row.setting_value
    data = json.loads(value) if isinstance(value, str) else dict(value or {})
    for tab in data.get('tabs') or []:
        if tab.get('key') == 'all_cases':
            tab['label'] = label
    row.setting_value = json.dumps(data, ensure_ascii=False)
    row.save()


def forwards(apps, schema_editor):
    _set(apps, 'All Cases (Police Station)')


def backwards(apps, schema_editor):
    _set(apps, 'All Cases')


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only edits the label of one tab in the preventive.list_tabs module_settings row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0276_preventive_tab_allow_add'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
