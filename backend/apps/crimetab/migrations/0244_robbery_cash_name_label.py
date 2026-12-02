from django.db import migrations

"""
Migration 0244: on Robbery / Dacoity Cash items the name box reads "Cash"
(data only)

Robbery / Dacoity stolen property list: the item's name box (rd_stolen_name)
gets a field_config type_labels entry "Cash" for the Cash type (as 0229 did
for Vehicle). Other types keep their labels. Backwards removes only this
entry. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_stolen_name'
CASH = 'Cash'
LABEL = 'Cash'


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    labels = dict(cfg.get('type_labels') or {})
    if add:
        labels[CASH] = LABEL
    else:
        labels.pop(CASH, None)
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
        ('crimetab', '0243_robbery_electronic_no_earbuds'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
