from django.db import migrations

"""
Migration 0208: Robbery / Dacoity person cards, four fields per line (data only)

- Injured Persons and Deceased Persons get field_config card_columns = 4: each
  person is a compact card with four fields per line (two on a phone), its
  Add button in the list's heading (DynamicRepeatingGroupWidget).
- "Person Died?" (rd_injured_died) becomes a checkbox; a ticked box is saved
  as "Yes", so the death, inquest and exhumation fields still open on it.
On 2026-11-27 no case had any saved value for the Robbery / Dacoity template.

Backwards puts the radio back and removes card_columns. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
CARD_LISTS = ('rd_injured_persons', 'rd_deceased_persons')
DIED = 'rd_injured_died'
YES_NO = '/api/options/yes_no/'


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for f in FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key__in=CARD_LISTS):
        cfg = dict(f.field_config or {})
        cfg['card_columns'] = 4
        f.field_config = cfg
        f.save(update_fields=['field_config'])
    FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=DIED).update(
        field_type='checkbox', options_source=None)


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for f in FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key__in=CARD_LISTS):
        cfg = dict(f.field_config or {})
        cfg.pop('card_columns', None)
        f.field_config = cfg
        f.save(update_fields=['field_config'])
    FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=DIED).update(
        field_type='radio', options_source=YES_NO)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0207_recovered_property_own_section'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
