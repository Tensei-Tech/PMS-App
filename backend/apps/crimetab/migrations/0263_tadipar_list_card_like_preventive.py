import importlib
import json

from django.db import migrations

"""
Migration 0263: Tadipar list card laid out like the Preventive list (data only)

module_settings tadipar / list_card: the first two columns are boxed badges
("style": "badge", like CR No. / Category on the Preventive list), the others share the
row ("flex") or keep a width ("width") on a narrow screen, and the actions are
Edit / View / PDF only (the Preventive list has no Delete). Backwards puts the
migration 0262 card back. Idempotent.
"""

LIST_CARD = {
    'sr_label': 'Sr.',
    'empty_value': '—',
    'columns': [
        {'label': 'Order No.', 'keys': ['order_number'], 'style': 'badge', 'width': 105},
        {'label': 'Age', 'keys': ['age'], 'style': 'badge', 'width': 82},
        {'label': 'Externed Name', 'keys': ['externed_name'], 'icon': 'person', 'flex': 4, 'width': 130},
        {'label': 'Order Date', 'keys': ['order_date'], 'icon': 'calendar', 'flex': 3, 'width': 95},
        {'label': 'Externment Period', 'keys': ['period_from', 'period_to'], 'join': ' - ',
         'icon': 'calendar', 'flex': 4, 'width': 135},
    ],
    'actions': [
        {'key': 'edit', 'label': 'Edit', 'icon': 'edit'},
        {'key': 'view', 'label': 'View', 'icon': 'view'},
        {'key': 'pdf', 'label': 'PDF', 'icon': 'pdf'},
    ],
}


def _put(apps, value):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    ModuleSetting.objects.update_or_create(
        module_key='tadipar', setting_key='list_card',
        defaults={'setting_value': json.dumps(value, ensure_ascii=False)})


def forwards(apps, schema_editor):
    _put(apps, LIST_CARD)


def backwards(apps, schema_editor):
    earlier = importlib.import_module('apps.crimetab.migrations.0262_tadipar_list_card')
    _put(apps, earlier.LIST_CARD)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only rewrites the value of one module_settings row (tadipar.list_card); no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0262_tadipar_list_card'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
