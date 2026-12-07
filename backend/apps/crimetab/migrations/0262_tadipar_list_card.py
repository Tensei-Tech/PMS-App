import json

from django.db import migrations

"""
Migration 0262: Tadipar list card kept in the database (data only)

module_settings tadipar / list_card: the row-style card the Tadipar list draws (like
the Preventive list): the Sr. label, the columns (label, the case keys they read,
a separator for several keys, an icon name), the action buttons and the placeholder
for an empty value. Served by /api/list-card/<module_key>/. Backwards removes the row.
Idempotent.
"""

LIST_CARD = {
    'sr_label': 'Sr.',
    'empty_value': '—',
    'columns': [
        {'label': 'Externed Name', 'keys': ['externed_name'], 'icon': 'person'},
        {'label': 'Age', 'keys': ['age'], 'icon': 'tag'},
        {'label': 'Order No.', 'keys': ['order_number'], 'icon': 'tag'},
        {'label': 'Order Date', 'keys': ['order_date'], 'icon': 'calendar'},
        {'label': 'Externment Period', 'keys': ['period_from', 'period_to'], 'join': ' - ', 'icon': 'calendar'},
    ],
    'actions': [
        {'key': 'edit', 'label': 'Edit', 'icon': 'edit'},
        {'key': 'view', 'label': 'View', 'icon': 'view'},
        {'key': 'pdf', 'label': 'PDF', 'icon': 'pdf'},
        {'key': 'delete', 'label': 'Delete', 'icon': 'delete'},
    ],
}


def forwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.update_or_create(
        module_key='tadipar', setting_key='list_card',
        defaults={'setting_value': json.dumps(LIST_CARD, ensure_ascii=False)})


def backwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.filter(module_key='tadipar', setting_key='list_card').delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds / removes one module_settings row (tadipar.list_card); no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0261_preventive_texts_and_mapping_to_database'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
