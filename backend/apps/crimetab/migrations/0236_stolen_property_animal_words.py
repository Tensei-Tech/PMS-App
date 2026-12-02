import importlib

from django.db import migrations

"""
Migration 0236: the Cattle / Animal picker uses plain male / female / young
words (data only)

Theft, Robbery / Dacoity and HBT stolen property lists: the cattle picker on
the name box (0227) now offers these words, one line per animal:

    Buffalo   Bull Buffalo | Cow Buffalo   | Buffalo Calf
    Cattle    Bull         | Cow           | Calf
    Pig       Male Pig     | Female Pig    | Piglet
    Sheep     Male Sheep   | Female Sheep  | Lamb
    Goat      Male Goat    | Female Goat   | Kid
    Dog       Male Dog     | Female Dog    | Puppy
    Cat       Male Cat     | Female Cat    | Kitten
    Chicken   Cock         | Hen           | Chick

Duck is no longer listed (type it under Other). A pick is still saved as
"<animal> · <word>" (e.g. "Pig · Female Pig"). On 2026-12-01 no case had a
saved animal pick. Only the choices change; Other stays. Backwards puts
back 0227's words. Idempotent.
"""

M0227 = importlib.import_module('apps.crimetab.migrations.0227_stolen_property_animal_picker')
PLANS = M0227.PLANS

ANIMALS = [
    ['Buffalo', ['Bull Buffalo', 'Cow Buffalo', 'Buffalo Calf']],
    ['Cattle', ['Bull', 'Cow', 'Calf']],
    ['Pig', ['Male Pig', 'Female Pig', 'Piglet']],
    ['Sheep', ['Male Sheep', 'Female Sheep', 'Lamb']],
    ['Goat', ['Male Goat', 'Female Goat', 'Kid']],
    ['Dog', ['Male Dog', 'Female Dog', 'Puppy']],
    ['Cat', ['Male Cat', 'Female Cat', 'Kitten']],
    ['Chicken', ['Cock', 'Hen', 'Chick']],
]


def _set_choices(apps, animals):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, (key, cattle) in PLANS.items():
        f = FieldTemplateField.objects.filter(
            template__template_name=tmpl_name, field_key=key).first()
        if f is None:
            continue
        cfg = dict(f.field_config or {})
        pickers = dict(cfg.get('type_pickers') or {})
        picker = dict(pickers.get(cattle) or M0227.PICKER)
        picker['choices'] = [list(a) for a in animals]
        pickers[cattle] = picker
        cfg['type_pickers'] = pickers
        f.field_config = cfg
        f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _set_choices(apps, ANIMALS)


def backwards(apps, schema_editor):
    _set_choices(apps, M0227.ANIMALS)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0235_robbery_building_material_picker'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
