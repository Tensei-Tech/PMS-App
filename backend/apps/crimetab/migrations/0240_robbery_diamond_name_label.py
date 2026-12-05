from django.db import migrations

"""
Migration 0240: on Robbery / Dacoity Diamond and Precious Stone items the
name box reads "Diamond and Stone Name" (data only)

The name box (rd_stolen_name) type_labels entry that 0238 set to "Diamond
and Stone" now reads "Diamond and Stone Name". Other types keep their
labels. Backwards puts back "Diamond and Stone". Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_stolen_name'
DIAMOND = 'Diamond and Precious Stone'
OLD, NEW = 'Diamond and Stone', 'Diamond and Stone Name'


def _label(apps, label):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    labels = dict(cfg.get('type_labels') or {})
    labels[DIAMOND] = label
    cfg['type_labels'] = labels
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _label(apps, NEW)


def backwards(apps, schema_editor):
    _label(apps, OLD)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0239_robbery_agricultural_picker'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
