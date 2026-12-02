from django.db import migrations

"""
Migration 0250: A.D. "Deceased Person" list looks like the Common Form's
person cards (data only)

"AD Form Fields" (0125, 0173):
- ad_persons gets field_config card_columns 4 (each person a compact card,
  four fields per line, two on a phone; Add in the card's heading) and
  header_switch: the card's heading holds a small Known | Unknown switch
  (ad_deceased_identity, Known for a new card), like Murder (0219).
- The ticks PM, PM Report and FSL / CA Send get field_config pairs_with
  their own date, so each tick and its date share one tile.
Only field_config changes; no saved value moves. Backwards removes these
keys. Idempotent.
"""

TEMPLATE_NAME = 'AD Form Fields'
GROUP_KEY = 'ad_persons'
IDENTITY_KEY = 'ad_deceased_identity'
GROUP_CONFIG = {
    'card_columns': 4,
    'header_switch': {'field': IDENTITY_KEY, 'options': ['Known', 'Unknown']},
}
PAIRS = {
    'ad_postmortem': 'ad_postmortem_date',
    'ad_pm_report': 'ad_pm_report_date',
    'ad_fsl_ca_sent': 'ad_fsl_ca_sent_date',
}


def _set(f, **values):
    cfg = dict(f.field_config or {})
    for k, v in values.items():
        if v is None:
            cfg.pop(k, None)
        else:
            cfg[k] = v
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    fields = FieldTemplateField.objects.filter(template__template_name=TEMPLATE_NAME)
    for f in fields.filter(field_key=GROUP_KEY):
        _set(f, **GROUP_CONFIG)
    for f in fields.filter(field_key__in=PAIRS):
        _set(f, pairs_with=PAIRS[f.field_key])


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    fields = FieldTemplateField.objects.filter(template__template_name=TEMPLATE_NAME)
    for f in fields.filter(field_key=GROUP_KEY):
        _set(f, card_columns=None, header_switch=None)
    for f in fields.filter(field_key__in=PAIRS):
        _set(f, pairs_with=None)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0249_robbery_atm_like_cash'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
