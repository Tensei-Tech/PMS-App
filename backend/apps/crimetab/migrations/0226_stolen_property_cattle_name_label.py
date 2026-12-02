from django.db import migrations

"""
Migration 0226: on Cattle / Animal stolen items the name box reads
"Cattle / Animal" (data only)

Theft, Robbery / Dacoity and HBT stolen property lists: the item's name box
(field_config type_labels, as 0220 / 0221 did for Precious Metal) gets a
label for the cattle type, whose value differs by tab ("Cattle / Animal
Theft" in Theft and HBT, "Cattle / Animal" in Robbery / Dacoity). Other
types keep their labels. Backwards removes only this entry. Idempotent.
"""

LABEL = 'Cattle / Animal'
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
        labels = dict(cfg.get('type_labels') or {})
        if add:
            labels[cattle] = LABEL
        else:
            labels.pop(cattle, None)
        if labels:
            cfg['type_labels'] = labels
        else:
            cfg.pop('type_labels', None)
        f.field_config = cfg
        f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _apply(apps, True)


def backwards(apps, schema_editor):
    _apply(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0225_stolen_property_recovery_note'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
