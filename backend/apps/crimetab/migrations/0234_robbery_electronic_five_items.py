import importlib

from django.db import migrations

"""
Migration 0234: the Robbery / Dacoity Mobile and Electronic Instrument item
picker lists five items (data only)

The name box picker added by 0231 now offers only Smartphone, TV, Laptops,
Earbuds and Smartwatches (two to a line), then "Other (type)" to type any
other item. Saved answers are unchanged: an item no longer listed shows as
typed. Backwards puts back 0231's ten items. Idempotent.
"""

M0231 = importlib.import_module('apps.crimetab.migrations.0231_robbery_electronic_item_picker')
TEMPLATE = M0231.TEMPLATE
KEY = M0231.KEY
ELECTRONIC = M0231.ELECTRONIC
ITEMS = ['Smartphone', 'TV', 'Laptops', 'Earbuds', 'Smartwatches']


def _set_items(apps, items):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    pickers = dict(cfg.get('type_pickers') or {})
    picker = dict(pickers.get(ELECTRONIC) or M0231.PICKER)
    picker['choices'] = list(items)
    pickers[ELECTRONIC] = picker
    cfg['type_pickers'] = pickers
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _set_items(apps, ITEMS)


def backwards(apps, schema_editor):
    _set_items(apps, M0231.ITEMS)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0233_robbery_vehicle_type_other_typed'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
