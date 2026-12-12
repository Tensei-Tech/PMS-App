import json

from django.db import migrations

"""
Migration 0276: which Preventive list tab shows the Add Case button (data only)

module_settings preventive / list_tabs: each tab gets `allow_add` (true only for
other_preventive). The list shows the Add Case button only on a tab that allows it.
Backwards removes the flag. Idempotent.
"""

ALLOW_ADD = {'other_preventive': True}


def _set(apps, on):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    row = ModuleSetting.objects.filter(module_key='preventive', setting_key='list_tabs').first()
    if not row:
        return
    value = row.setting_value
    data = json.loads(value) if isinstance(value, str) else dict(value or {})
    for tab in data.get('tabs') or []:
        if on:
            tab['allow_add'] = bool(ALLOW_ADD.get(tab.get('key'), False))
        else:
            tab.pop('allow_add', None)
    row.setting_value = json.dumps(data, ensure_ascii=False)
    row.save()


def forwards(apps, schema_editor):
    _set(apps, True)


def backwards(apps, schema_editor):
    _set(apps, False)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only edits the preventive.list_tabs module_settings row (adds allow_add flags); no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0275_preventive_edit_focus_section'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
