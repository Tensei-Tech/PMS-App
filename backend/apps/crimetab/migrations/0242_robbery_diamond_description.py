from django.db import migrations

"""
Migration 0242: Robbery / Dacoity Diamond and Precious Stone items get a
Description / Markings box, before the value (data only)

Robbery / Dacoity stolen property list:
- Description / Markings (rd_stolen_description) adds "Diamond and Precious
  Stone" to its field_config show_for_types, so a diamond line reads Diamond
  and Stone Name, Description / Markings, Value (₹), Recovered, Returned.
- Its display_order moves from 2018 to 2015, so it comes before the diamond
  line's value (rd_ornament_value, 2017). On every other type it still sits
  between the name (2013) and Estimated Value (2028).
Backwards takes the type out again and puts the order back. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_stolen_description'
DIAMOND = 'Diamond and Precious Stone'
OLD_ORDER, NEW_ORDER = 2018, 2015


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    types = [t for t in (cfg.get('show_for_types') or []) if t != DIAMOND]
    if add:
        types.append(DIAMOND)
    cfg['show_for_types'] = types
    f.field_config = cfg
    f.display_order = NEW_ORDER if add else OLD_ORDER
    f.save(update_fields=['field_config', 'display_order'])


def forwards(apps, schema_editor):
    _apply(apps, True)


def backwards(apps, schema_editor):
    _apply(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0241_robbery_diamond_stone_picker'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
