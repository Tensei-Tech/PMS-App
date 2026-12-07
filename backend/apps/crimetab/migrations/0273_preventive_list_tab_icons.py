import json

from django.db import migrations

"""
Migration 0273: icons for the Preventive list tabs (data only)

module_settings preventive / list_tabs: each tab gets an `icon` name; the list draws the tabs as
cards (like the DAR cards) and the app maps the name to its icon.

Backwards removes the icons. Idempotent.
"""

ICONS = {'my_cases': 'person', 'all_cases': 'folder', 'other_preventive': 'shield'}


def _set(apps, with_icons):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    row = ModuleSetting.objects.filter(module_key='preventive', setting_key='list_tabs').first()
    if not row:
        return
    value = row.setting_value
    data = json.loads(value) if isinstance(value, str) else dict(value or {})
    for tab in data.get('tabs') or []:
        if with_icons:
            tab['icon'] = ICONS.get(tab.get('key'), tab.get('icon', ''))
        else:
            tab.pop('icon', None)
    row.setting_value = json.dumps(data, ensure_ascii=False)
    row.save()


def forwards(apps, schema_editor):
    _set(apps, True)


def backwards(apps, schema_editor):
    _set(apps, False)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only edits the preventive.list_tabs module_settings row (adds icon names); no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0272_preventive_list_tabs'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
