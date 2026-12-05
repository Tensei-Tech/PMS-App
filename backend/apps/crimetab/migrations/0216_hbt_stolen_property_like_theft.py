import importlib

from django.db import migrations

"""
Migration 0216: HBT stolen and recovered property drawn like Theft (data only)

HBT ("HBT Extra Fields") gets the Theft stolen property list (0203, 0206,
0214, 0215):
- The stolen property list hbt_stolen_props gets field_config layout
  "by_type": one line per item, grouped by type, the list shows its totals.
- The case-level "Type of Theft" multi-select (hbt_theft_types) becomes the
  item's "Type of Property" dropdown (first column of each line), so the
  "Type of Theft" tab goes. Same option list (hbt_theft_types).
- Line: Type of Property, Name of Property, Description / Markings,
  Value (Rs) (sum_value, counted in the totals).
- Recovery is recorded on each stolen item (field_config part "recovery"):
  Recovered (tick), Recovery Date, Recovered From, Recovered Value
  (recovery_value), Returned to Owner (tick). hbt_recovered is new;
  hbt_recovered_datetime (now a date), hbt_recovered_from,
  hbt_recovered_value and hbt_recovered_return_to_owner move onto the items.
- Removed: hbt_stolen_total_value (the list shows its totals), the separate
  Recovered Property list (hbt_recovered_props, hbt_recovered_name) and
  hbt_recovered_given_to (Theft dropped "Handed Over To" in 0215). The
  "Recovered Property List" tab goes.
- Nothing in the list is required, as in Theft (0204).

On 2026-11-30 no case had any saved value for any HBT extra field.
Backwards puts every field back as 0153 made it. Idempotent.
"""

M0153 = importlib.import_module('apps.crimetab.migrations.0153_hbt_extra_fields')

TEMPLATE = M0153.TEMPLATE_NAME          # 'HBT Extra Fields'
LIST = M0153.STOLEN                     # 'hbt_stolen_props'
SECTION = M0153.SEC_STOLEN              # 'Stolen Property List'
TYPE_KEY = 'hbt_theft_types'
NAME_KEY = 'hbt_stolen_name'
RECOVERED_KEY = 'hbt_recovered'
UNTYPED_AS = 'Other'
RECOVERY_SECTION = 'Recovered Property'

# Line order: key: (label, field_type, options_source, field_config)
ITEM = [
    (TYPE_KEY, 'Type of Property', 'dropdown', '/api/options/hbt_theft_types/', {}),
    (NAME_KEY, 'Name of Property', 'text', None, {}),
    ('hbt_stolen_description', 'Description / Markings', 'text', None, {}),
    ('hbt_stolen_value', 'Value (₹)', 'number', None, {'sum_value': True}),
]
RECOVERY = [
    (RECOVERED_KEY, 'Recovered', 'checkbox', None, {'part': 'recovery'}),
    ('hbt_recovered_datetime', 'Recovery Date', 'date', None, {'part': 'recovery'}),
    ('hbt_recovered_from', 'Recovered From', 'text', None, {'part': 'recovery'}),
    ('hbt_recovered_value', 'Recovered Value (₹)', 'number', None,
     {'part': 'recovery', 'recovery_value': True}),
    ('hbt_recovered_return_to_owner', 'Returned to Owner', 'checkbox', None, {'part': 'recovery'}),
]
FIRST_ORDER = 20
REMOVED = ['hbt_stolen_total_value', 'hbt_recovered_props', 'hbt_recovered_name',
           'hbt_recovered_given_to']
NEW_KEYS = [RECOVERED_KEY]
_LIST_KEYS = ('layout', 'type_field', 'untyped_as', 'recovery_section', 'recovered_field',
              'name_field')


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')

    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE).first()
    if tmpl is None:
        return
    lst = FieldTemplateField.objects.filter(template=tmpl, field_key=LIST).first()
    if lst is None:
        return

    for i, (key, label, ftype, opts, cfg) in enumerate(ITEM + RECOVERY):
        f, _ = FieldTemplateField.objects.get_or_create(
            template=tmpl, field_key=key,
            defaults={'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                      'is_required': False, 'section': SECTION,
                      'display_order': FIRST_ORDER + 1 + i, 'parent_field_key': LIST},
        )
        f.field_label, f.field_type, f.is_required = label, ftype, False
        f.section, f.display_order, f.parent_field_key = SECTION, FIRST_ORDER + 1 + i, LIST
        f.depends_on_field_key = f.depends_on_value = None
        f.options_source = opts
        f.field_config = dict(cfg)
        f.save()

    FieldTemplateField.objects.filter(template=tmpl, field_key__in=REMOVED).delete()

    cfg = dict(lst.field_config or {})
    cfg.update({'layout': 'by_type', 'type_field': TYPE_KEY, 'untyped_as': UNTYPED_AS,
                'recovery_section': RECOVERY_SECTION, 'recovered_field': RECOVERED_KEY,
                'name_field': NAME_KEY})
    lst.field_config = cfg
    lst.section, lst.display_order = SECTION, FIRST_ORDER
    lst.save(update_fields=['field_config', 'section', 'display_order'])


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')

    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE).first()
    if tmpl is None:
        return
    FieldTemplateField.objects.filter(template=tmpl, field_key__in=NEW_KEYS).delete()
    for label, key, ftype, section, order, opts, parent, required in M0153.FIELDS:
        f, _ = FieldTemplateField.objects.get_or_create(
            template=tmpl, field_key=key,
            defaults={'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                      'is_required': required, 'section': section, 'display_order': order},
        )
        f.field_label, f.field_type, f.is_required = label, ftype, required
        f.section, f.display_order, f.options_source = section, order, opts
        f.parent_field_key = parent or ''
        f.depends_on_field_key = f.depends_on_value = None
        cfg = dict(f.field_config or {})
        for k in ('sum_value', 'part', 'recovery_value', *_LIST_KEYS):
            cfg.pop(k, None)
        f.field_config = cfg
        f.save()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes four HBT form-config rows (hbt_stolen_total_value, hbt_recovered_props, '
        'hbt_recovered_name, hbt_recovered_given_to) and moves the recovery fields onto the '
        'stolen items; on 2026-11-30 no case had a saved value for any HBT extra field. '
        'Backwards recreates every field as 0153 made it.'
    )

    dependencies = [
        ('crimetab', '0215_recovery_no_handed_over_to'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
