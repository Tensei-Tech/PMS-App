import copy

from django.db import migrations

from ._0270_theft_hbt_before import BEFORE, SPOT_BEFORE

"""
Migration 0270: Theft and HBT Stolen Property copied from Robbery / Dacoity
(data only)

The Stolen Property list of Theft (theft_stolen_props) and HBT
(hbt_stolen_props) becomes an exact copy of Robbery / Dacoity's
(rd_stolen_props): the same types, fields, labels, name pickers (notes,
animals, wires, stones, electronics...), vehicle panel, cash count x note =
total, and the same Recovered Property part. Each field keeps its form's own
key prefix (rd_x -> theft_x / hbt_x) and section.

- HBT picks from Robbery's type list (robbery_property_types).
- Theft picks from the same list plus its own three types, kept on request:
  Petrol, Diesel / Fuel; Document; Sand / Mineral (new option group
  theft_property_types). They use the plain name, description and value.
- Theft's long per-type questions (animal breed / age / weight, IMEI, cable
  owner, crop rate...) are removed: no case had a saved answer on 2026-12-05.
- Theft's "Theft Spot Details" section (exact place, type of location, spot
  photo / video, footprint, fingerprint) is removed, on request: no saved
  answers either.

Backwards puts back every Theft and HBT field as it was (_0270_theft_hbt_before).
Idempotent.
"""

SOURCE_GROUP = 'rd_stolen_props'
SOURCE_BASE = 2010  # rd_stolen_props display_order

THEFT_EXTRA_TYPES = ['Petrol, Diesel / Fuel', 'Document', 'Sand / Mineral']
THEFT_TYPES_GROUP = 'theft_property_types'

FORMS = {
    'theft_stolen_props': {
        'prefix': 'theft_',
        'keys': {
            'rd_property_types': 'theft_types',
            'rd_property_type_other': 'theft_type_other',
            'rd_recovered_date': 'theft_recovered_date',
            'rd_returned_to_owner': 'theft_return_to_owner',
        },
        'types_url': f'/api/options/{THEFT_TYPES_GROUP}/',
        'extra_types': THEFT_EXTRA_TYPES,
    },
    'hbt_stolen_props': {
        'prefix': 'hbt_',
        'keys': {
            'rd_property_types': 'hbt_theft_types',
            'rd_property_type_other': 'hbt_type_other',
            'rd_recovered_date': 'hbt_recovered_datetime',
            'rd_returned_to_owner': 'hbt_recovered_return_to_owner',
        },
        'types_url': '/api/options/robbery_property_types/',
        'extra_types': [],
    },
}

THEFT_TEMPLATE = 'Property / Theft Extra Template'
SPOT_SECTION = 'Theft Spot Details'

# Fields whose show_for_types also list Theft's extra types
PLAIN_FIELDS = ('rd_stolen_description', 'rd_stolen_value')


def _target_key(form, key):
    if not key:
        return key
    return form['keys'].get(key) or (
        form['prefix'] + key[3:] if key.startswith('rd_') else key)


def _map_config(form, src_key, cfg):
    cfg = copy.deepcopy(cfg or {})
    for name in ('name_field', 'type_field', 'recovered_field'):
        if cfg.get(name):
            cfg[name] = _target_key(form, cfg[name])
    if isinstance(cfg.get('product_of'), list):
        cfg['product_of'] = [_target_key(form, k) for k in cfg['product_of']]
    if src_key in PLAIN_FIELDS and form['extra_types'] and 'show_for_types' in cfg:
        shown = list(cfg['show_for_types'])
        cfg['show_for_types'] = shown + [t for t in form['extra_types'] if t not in shown]
    return cfg


def _theft_type_options(apps):
    O = apps.get_model('crimetab', 'OptionValue')
    robbery = list(O.objects.filter(option_group='robbery_property_types', is_active=True)
                   .order_by('display_order', 'id').values_list('option_value', flat=True))
    values = [v for v in robbery if v != 'Other'] + THEFT_EXTRA_TYPES + ['Other']
    for i, value in enumerate(values, start=1):
        O.objects.update_or_create(option_group=THEFT_TYPES_GROUP, option_value=value,
                                   defaults={'display_order': i, 'is_active': True})


def forwards(apps, schema_editor):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    F.objects.filter(template__template_name=THEFT_TEMPLATE, section=SPOT_SECTION).delete()
    source = F.objects.filter(field_key=SOURCE_GROUP).first()
    if source is None:
        return
    _theft_type_options(apps)
    children = list(F.objects.filter(parent_field_key=SOURCE_GROUP).order_by('display_order'))
    for group_key, form in FORMS.items():
        group = F.objects.filter(field_key=group_key).first()
        if group is None:
            continue
        group.field_config = _map_config(form, SOURCE_GROUP, source.field_config)
        group.save(update_fields=['field_config'])
        kept = set()
        for src in children:
            key = _target_key(form, src.field_key)
            kept.add(key)
            values = {
                'field_label': src.field_label,
                'field_source': src.field_source,
                'field_type': src.field_type,
                'is_required': src.is_required,
                'section': group.section,
                'display_order': group.display_order + (src.display_order - SOURCE_BASE),
                'depends_on_field_key': _target_key(form, src.depends_on_field_key),
                'depends_on_value': src.depends_on_value,
                'options_source': (form['types_url'] if src.field_key == 'rd_property_types'
                                   else src.options_source),
                'parent_field_key': group_key,
                'field_config': _map_config(form, src.field_key, src.field_config),
            }
            row = F.objects.filter(template=group.template, field_key=key).first()
            if row is None:
                F.objects.create(template=group.template, field_key=key, **values)
            else:
                for name, value in values.items():
                    setattr(row, name, value)
                row.save()
        F.objects.filter(parent_field_key=group_key).exclude(field_key__in=kept).delete()


def backwards(apps, schema_editor):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    T = apps.get_model('crimetab', 'FieldTemplate')
    O = apps.get_model('crimetab', 'OptionValue')
    before_keys = {row['field_key'] for row in BEFORE}
    F.objects.filter(parent_field_key__in=FORMS).exclude(field_key__in=before_keys).delete()
    for row in BEFORE + SPOT_BEFORE:
        row = dict(row)
        template = T.objects.filter(template_name=row.pop('template')).first()
        if template is None:
            continue
        F.objects.update_or_create(template=template, field_key=row.pop('field_key'),
                                   defaults=row)
    O.objects.filter(option_group=THEFT_TYPES_GROUP).delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        "Deletes Theft's and HBT's old Stolen Property field rows and Theft's Spot Details "
        '(and, backwards, the copied ones and the theft_property_types options); on '
        '2026-12-05 no case had a saved Theft or HBT property or spot answer on the shared '
        'DB (one case held only empty spot date stamps). Backwards restores every '
        'field from _0270_theft_hbt_before.'
    )

    dependencies = [
        ('crimetab', '0269_religion_list_everywhere'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
