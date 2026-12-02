from django.db import migrations

"""
Migration 0238: Robbery / Dacoity Diamond and Precious Stone items: the name
box reads "Diamond and Stone" and there is no Metal box (data only)

Robbery / Dacoity stolen property list, "Diamond and Precious Stone" lines:
- The name box (rd_stolen_name) gets a field_config type_labels entry
  "Diamond and Stone" (as 0229 did for Vehicle).
- Metal (rd_ornament_metal) no longer shows: the type is taken out of its
  depends_on_value, so it stays on Precious Metal / Jewellery and Any Metal
  lines. Its Other Metal box follows it. Value stays.
On 2026-12-01 no case had a Diamond and Precious Stone item. Backwards puts
the type back in Metal's list and removes the label entry. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
NAME_KEY = 'rd_stolen_name'
METAL_KEY = 'rd_ornament_metal'
DIAMOND = 'Diamond and Precious Stone'
LABEL = 'Diamond and Stone'


def _fields(apps):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    q = FieldTemplateField.objects.filter(template__template_name=TEMPLATE)
    return q.filter(field_key=NAME_KEY).first(), q.filter(field_key=METAL_KEY).first()


def forwards(apps, schema_editor):
    name, metal = _fields(apps)
    if name is not None:
        cfg = dict(name.field_config or {})
        labels = dict(cfg.get('type_labels') or {})
        labels[DIAMOND] = LABEL
        cfg['type_labels'] = labels
        name.field_config = cfg
        name.save(update_fields=['field_config'])
    if metal is not None:
        types = [t for t in (metal.depends_on_value or '').split('|') if t and t != DIAMOND]
        metal.depends_on_value = '|'.join(types)
        metal.save(update_fields=['depends_on_value'])


def backwards(apps, schema_editor):
    name, metal = _fields(apps)
    if name is not None:
        cfg = dict(name.field_config or {})
        labels = dict(cfg.get('type_labels') or {})
        labels.pop(DIAMOND, None)
        if labels:
            cfg['type_labels'] = labels
        else:
            cfg.pop('type_labels', None)
        name.field_config = cfg
        name.save(update_fields=['field_config'])
    if metal is not None:
        types = [t for t in (metal.depends_on_value or '').split('|') if t]
        if DIAMOND not in types:
            types.append(DIAMOND)
        metal.depends_on_value = '|'.join(types)
        metal.save(update_fields=['depends_on_value'])


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0237_robbery_religious_item_picker'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
