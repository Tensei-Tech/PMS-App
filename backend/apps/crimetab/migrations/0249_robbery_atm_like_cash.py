import importlib

from django.db import migrations

"""
Migration 0249: Robbery / Dacoity ATM and Banking Related items look like
Cash items (data only)

An "ATM and Banking Related" line now reads, as a Cash line does:
Cash (note picker), Count of Notes, Total (note value × count), Recovered,
Returned.
- Count of Notes (rd_cash_note_count) and Total (rd_cash_total) show for
  ATM too: their depends_on_value becomes "Cash|ATM and Banking Related".
  Total keeps product_of (0248) and sum_value, so it is the line's value.
- The name box (rd_stolen_name) gets, for the ATM type, the Cash label
  (0244) and the Cash note picker (0247).
- Description / Markings and Estimated Value no longer show on ATM lines
  (ATM is taken out of their field_config show_for_types), as on Cash.
On 2026-12-01 no case had an ATM and Banking Related item. Backwards puts
every one of these back. Idempotent.
"""

M0247 = importlib.import_module('apps.crimetab.migrations.0247_robbery_cash_note_picker')
TEMPLATE = 'Robbery / Dacoity Extra Fields'
ATM = 'ATM and Banking Related'
CASH = 'Cash'
CASH_FIELDS = ('rd_cash_note_count', 'rd_cash_total')
HIDE_ON_ATM = ('rd_stolen_description', 'rd_stolen_value')
NAME = 'rd_stolen_name'


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    q = FieldTemplateField.objects.filter(template__template_name=TEMPLATE)

    for key in CASH_FIELDS:
        f = q.filter(field_key=key).first()
        if f is None:
            continue
        types = [t for t in (f.depends_on_value or '').split('|') if t and t != ATM]
        if add:
            types.append(ATM)
        f.depends_on_value = '|'.join(types)
        f.save(update_fields=['depends_on_value'])

    for key in HIDE_ON_ATM:
        f = q.filter(field_key=key).first()
        if f is None:
            continue
        cfg = dict(f.field_config or {})
        types = [t for t in (cfg.get('show_for_types') or []) if t != ATM]
        if not add:
            types.insert(1, ATM)   # where 0203 had it, after Cattle / Animal
        cfg['show_for_types'] = types
        f.field_config = cfg
        f.save(update_fields=['field_config'])

    f = q.filter(field_key=NAME).first()
    if f is not None:
        cfg = dict(f.field_config or {})
        labels = dict(cfg.get('type_labels') or {})
        pickers = dict(cfg.get('type_pickers') or {})
        if add:
            labels[ATM] = labels.get(CASH, 'Cash')
            pickers[ATM] = dict(pickers.get(CASH) or M0247.PICKER)
        else:
            labels.pop(ATM, None)
            pickers.pop(ATM, None)
        cfg['type_labels'] = labels
        cfg['type_pickers'] = pickers
        f.field_config = cfg
        f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _apply(apps, True)


def backwards(apps, schema_editor):
    _apply(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0248_robbery_cash_total_auto'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
