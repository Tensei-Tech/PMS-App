from django.db import migrations

"""
Migration 0275: Mischief Damage Property gets Type of Mischief and Property
Name, all four boxes on one line (data only)

Each damaged property (mischief_damaged_property) now has, in this order:
1. Type of Mischief: tick one or more in a list under the box (field_config
   picker "dropdown"); "Other" stays at the bottom and opens a box to type
2. Property Name (new)
3. Description, 4. Value (Rs): unchanged keys, numbered
Total Value still adds up the values. No case had a saved Mischief answer on
2026-12-05. Backwards removes the two new fields and the option list.
Idempotent.
"""

TEMPLATE = 'Mischief Extra Fields'
GROUP = 'mischief_damaged_property'
SECTION = 'Damage Property Details'
OPTION_GROUP = 'mischief_types'
TYPES = [
    'Ownership: Government',
    'Ownership: Private',
    'Estimated Loss Amount (₹)',
    'Actual Loss Amount (₹)',
    'Method of Damage',
    'Evidence of Damage',
    'Valuation / Assessment Report',
    'Other',
]
NEW_FIELDS = [
    # key, label, type, order, options_source, field_config
    ('mischief_type', '1. Type of Mischief', 'multi_select', 2011,
     f'/api/options/{OPTION_GROUP}/', {'picker': 'dropdown'}),
    ('mischief_property_name', '2. Property Name', 'text', 2012, None, {}),
]
# key: (label, order) before -> after
RENUMBERED = {
    'mischief_property_description': (('Description', 2020), ('3. Description', 2013)),
    'mischief_property_value': (('Value (₹)', 2030), ('4. Value (₹)', 2014)),
}
COLUMNS = 4


def _fields(apps):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    return F.objects.filter(template__template_name=TEMPLATE)


def forwards(apps, schema_editor):
    O = apps.get_model('crimetab', 'OptionValue')
    F = apps.get_model('crimetab', 'FieldTemplateField')
    group = _fields(apps).filter(field_key=GROUP).first()
    if group is None:
        return
    for i, value in enumerate(TYPES, start=1):
        O.objects.update_or_create(option_group=OPTION_GROUP, option_value=value,
                                   defaults={'display_order': i, 'is_active': True})
    cfg = dict(group.field_config or {})
    cfg['card_columns'] = COLUMNS
    group.field_config = cfg
    group.save(update_fields=['field_config'])
    for key, label, ftype, order, source, config in NEW_FIELDS:
        F.objects.update_or_create(template=group.template, field_key=key, defaults={
            'field_label': label, 'field_source': 'custom', 'field_type': ftype,
            'is_required': False, 'section': group.section or SECTION,
            'display_order': order, 'options_source': source, 'parent_field_key': GROUP,
            'field_config': config})
    for key, (_, (label, order)) in RENUMBERED.items():
        _fields(apps).filter(field_key=key).update(field_label=label, display_order=order)


def backwards(apps, schema_editor):
    O = apps.get_model('crimetab', 'OptionValue')
    _fields(apps).filter(field_key__in=[f[0] for f in NEW_FIELDS]).delete()
    for key, ((label, order), _) in RENUMBERED.items():
        _fields(apps).filter(field_key=key).update(field_label=label, display_order=order)
    group = _fields(apps).filter(field_key=GROUP).first()
    if group is not None:
        cfg = dict(group.field_config or {})
        cfg.pop('card_columns', None)
        group.field_config = cfg
        group.save(update_fields=['field_config'])
    O.objects.filter(option_group=OPTION_GROUP).delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Backwards deletes the two fields and the mischief_types options this migration '
        'adds; no case had a saved Mischief answer on 2026-12-05.'
    )

    dependencies = [
        ('crimetab', '0274_theft_fewer_investigation_checks'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
