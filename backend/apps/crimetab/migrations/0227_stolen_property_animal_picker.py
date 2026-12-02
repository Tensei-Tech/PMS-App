from django.db import migrations

"""
Migration 0227: on Cattle / Animal stolen items the name box is an animal
picker (data only)

Theft, Robbery / Dacoity and HBT stolen property lists: the item's name box
(theft_stolen_name, rd_stolen_name, hbt_stolen_name) gets field_config
type_pickers for the cattle type. DynamicRepeatingGroupWidget draws it as a
dropdown: one line per animal with its Male / Female / Young words
(one pick, saved as "Cattle · Cow"), and Other, which opens a box to type
any animal (saved as typed). The answer stays in the name box, so lists and
the Recovered Property register keep showing it. Backwards removes only
this entry. Idempotent.
"""

# Animal: (male, female, young)
ANIMALS = [
    ['Buffalo', ['He-buffalo', 'She-buffalo', 'Buffalo calf']],
    ['Cattle', ['Bull / Ox', 'Cow', 'Calf']],
    ['Pig', ['Boar', 'Sow', 'Piglet']],
    ['Sheep', ['Ram', 'Ewe', 'Lamb']],
    ['Goat', ['Buck', 'Doe', 'Kid']],
    ['Dog', ['Dog', 'Bitch', 'Puppy']],
    ['Cat', ['Tom', 'Queen', 'Kitten']],
    ['Chicken', ['Rooster', 'Hen', 'Chick']],
    ['Duck', ['Drake', 'Duck', 'Duckling']],
]
PICKER = {'choices': ANIMALS, 'other': True}

# template: (name-box key, cattle type value)
PLANS = {
    'Property / Theft Extra Template': ('theft_stolen_name', 'Cattle / Animal Theft'),
    'Robbery / Dacoity Extra Fields': ('rd_stolen_name', 'Cattle / Animal'),
    'HBT Extra Fields': ('hbt_stolen_name', 'Cattle / Animal Theft'),
}


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, (key, cattle) in PLANS.items():
        f = FieldTemplateField.objects.filter(
            template__template_name=tmpl_name, field_key=key).first()
        if f is None:
            continue
        cfg = dict(f.field_config or {})
        pickers = dict(cfg.get('type_pickers') or {})
        if add:
            pickers[cattle] = PICKER
        else:
            pickers.pop(cattle, None)
        if pickers:
            cfg['type_pickers'] = pickers
        else:
            cfg.pop('type_pickers', None)
        f.field_config = cfg
        f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _apply(apps, True)


def backwards(apps, schema_editor):
    _apply(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0226_stolen_property_cattle_name_label'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
