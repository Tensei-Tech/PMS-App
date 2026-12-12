import importlib

from django.db import migrations

"""
Migration 0283: each seized liquor on one line (data only)

"Prohibition Extra Fields", section "Seized Liquor": for every liquor ticked in
Seized Liquor (Homemade, Country, Foreign, Other) one line of five fields,
drawn side by side (field_config 'row'; the line's title is 'row_title'):

  Sample taken           dropdown ml / Liter
  FSL sent               tick with its date, greyed out until a sample unit
                         is chosen ('locked_until')
  FSL report received    tick with its date, greyed out until FSL sent
  Seized                 checkbox; ticked, it shows Seized in (Bottle / Can /
                         Liter / Other) and, for Other, Specify unit
  Disposal               dropdown Destroyed / Other; Destroyed shows the
                         Destroyed date, Other the Other date

The two FSL steps use the step control of 0264 without their number
('no_number'). 'short_label' is the name shown on the line; field_label keeps
the liquor in front for reports.

Fields this replaces (Sample Taken Yes / No, Total Seized in ml / Liter, Total
Seized Quantity) are moved to the template "Prohibition Extra Fields (old)",
which no category uses: the form no longer shows them and the answers already
saved stay in case_extra_field_values. The Destroyed Date fields are kept and
now open on Disposal = Destroyed; a case with a destroyed date gets
Disposal = Destroyed. Specify Liquor Type moves up under the liquor list.

Backwards deletes the new fields with their answers, moves the old fields back
and restores 0148 / 0282. Idempotent.
"""

TEMPLATE_NAME = 'Prohibition Extra Fields'
OLD_TEMPLATE_NAME = 'Prohibition Extra Fields (old)'
SECTION = 'Seized Liquor'
LIST_KEY = 'proh_liquor_types'
YES = 'Yes'
YES_NO = '/api/options/yes_no/'
DESTROYED = 'Destroyed'
OTHER = 'Other'

OPTION_GROUPS = {
    'prohibition_seized_units': ['Bottle', 'Can', 'Liter', OTHER],
    'prohibition_disposal': [DESTROYED, OTHER],
}
SAMPLE_UNITS = '/api/options/prohibition_quantity_units/'  # ml, Liter (0148)
SEIZED_UNITS = '/api/options/prohibition_seized_units/'
DISPOSAL = '/api/options/prohibition_disposal/'

LIQUORS = [
    ('Homemade Liquor', 'proh_homemade'),
    ('Country Liquor (Desi Daru)', 'proh_country'),
    ('Foreign Liquor', 'proh_foreign'),
    (OTHER, 'proh_other'),
]
# Replaced by the line; moved to the old template with their answers
RETIRED = ['sample_taken', 'unit', 'quantity']


def _fields(name, prefix, base):
    """(key, label, type, order, options, depends_on_key, depends_on_value, config)"""
    title = 'Other Liquor' if name == OTHER else name
    row = {'row': prefix}
    return [
        (f'{prefix}_sample', f'{title}: Sample Taken', 'dropdown', base, SAMPLE_UNITS,
         LIST_KEY, name, {**row, 'row_title': title, 'step': 1, 'no_number': True,
                          'step_label': 'Sample taken'}),
        (f'{prefix}_fsl_sent', f'{title}: FSL Sent', 'radio', base + 1, YES_NO,
         LIST_KEY, name, {**row, 'step': 2, 'no_number': True, 'with_date': True,
                          'step_label': 'FSL sent', 'locked_until': f'{prefix}_sample'}),
        (f'{prefix}_fsl_sent_date', f'{title}: FSL Sent Date', 'date', base + 2, None,
         f'{prefix}_fsl_sent', YES, {}),
        (f'{prefix}_fsl_report', f'{title}: FSL Report Received', 'radio', base + 3, YES_NO,
         LIST_KEY, name, {**row, 'step': 3, 'no_number': True, 'with_date': True,
                          'step_label': 'FSL report received',
                          'locked_until': f'{prefix}_fsl_sent'}),
        (f'{prefix}_fsl_report_date', f'{title}: FSL Report Received Date', 'date', base + 4,
         None, f'{prefix}_fsl_report', YES, {}),
        (f'{prefix}_seized', f'{title}: Seized', 'checkbox', base + 5, None,
         LIST_KEY, name, {**row, 'short_label': 'Seized'}),
        (f'{prefix}_seized_unit', f'{title}: Seized In', 'dropdown', base + 6, SEIZED_UNITS,
         f'{prefix}_seized', None, {'short_label': 'Seized in'}),
        (f'{prefix}_seized_unit_other', f'{title}: Seized In (Other)', 'text', base + 7, None,
         f'{prefix}_seized_unit', OTHER, {'short_label': 'Specify unit'}),
        (f'{prefix}_disposal', f'{title}: Disposal', 'dropdown', base + 8, DISPOSAL,
         LIST_KEY, name, {**row, 'short_label': 'Disposal'}),
        (f'{prefix}_destroyed_date', f'{title}: Destroyed Date', 'date', base + 9, None,
         f'{prefix}_disposal', DESTROYED, {'short_label': 'Destroyed date'}),
        (f'{prefix}_disposal_other_date', f'{title}: Other Disposal Date', 'date', base + 10,
         None, f'{prefix}_disposal', OTHER, {'short_label': 'Other date'}),
    ]


FIELDS = [f for i, (name, prefix) in enumerate(LIQUORS)
          for f in _fields(name, prefix, 2100 + i * 20)]
# Kept from 0148 / 0282: their answers stay
KEPT = {f'{prefix}_destroyed_date' for _, prefix in LIQUORS}
NEW_KEYS = [f[0] for f in FIELDS if f[0] not in KEPT]
RETIRED_KEYS = [f'{prefix}_{s}' for _, prefix in LIQUORS for s in RETIRED]

_each_schema = importlib.import_module(
    'apps.crimetab.migrations.0167_ad_yes_no_to_checkboxes'
)._each_schema


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    OptionValue = apps.get_model('crimetab', 'OptionValue')
    CaseExtraFieldValue = apps.get_model('crimetab', 'CaseExtraFieldValue')

    for group, values in OPTION_GROUPS.items():
        for i, value in enumerate(values, 1):
            OptionValue.objects.update_or_create(
                option_group=group, option_value=value,
                defaults={'display_order': i * 10, 'is_active': True},
            )

    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return

    # Old fields leave the form; their answers stay with them
    old, _ = FieldTemplate.objects.get_or_create(
        template_name=OLD_TEMPLATE_NAME, defaults={'store_values_in_table': True})
    FieldTemplateField.objects.filter(template=tmpl, field_key__in=RETIRED_KEYS).update(
        template=old)

    # Specify Liquor Type right under the liquor list
    FieldTemplateField.objects.filter(template=tmpl, field_key='proh_other_name').update(
        display_order=2011)

    for key, label, ftype, order, opt_src, dep_key, dep_val, config in FIELDS:
        FieldTemplateField.objects.update_or_create(
            template=tmpl, field_key=key,
            defaults={
                'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                'is_required': False, 'section': SECTION, 'display_order': order,
                'options_source': opt_src, 'depends_on_field_key': dep_key,
                'depends_on_value': dep_val, 'parent_field_key': '',
                'field_config': config or None,
            },
        )

    # A destroyed date already saved: Disposal = Destroyed, so it still shows
    defs = {f.field_key: f for f in FieldTemplateField.objects.filter(
        template=tmpl, field_key__in=[k for k, *_ in FIELDS])}

    def fill_disposal():
        for _, prefix in LIQUORS:
            date_def = defs[f'{prefix}_destroyed_date']
            disposal_def = defs[f'{prefix}_disposal']
            dated = CaseExtraFieldValue.objects.filter(field_def=date_def).exclude(
                field_value__isnull=True).exclude(field_value='')
            for value in dated:
                CaseExtraFieldValue.objects.get_or_create(
                    case_id=value.case_id, field_def=disposal_def, row_no=value.row_no,
                    defaults={'field_value': DESTROYED})

    _each_schema(schema_editor, fill_disposal)


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    OptionValue = apps.get_model('crimetab', 'OptionValue')
    CaseExtraFieldValue = apps.get_model('crimetab', 'CaseExtraFieldValue')

    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is not None:
        ids = list(FieldTemplateField.objects.filter(template=tmpl, field_key__in=NEW_KEYS)
                   .values_list('field_def_id', flat=True))
        if ids:
            _each_schema(schema_editor, lambda: CaseExtraFieldValue.objects.filter(
                field_def_id__in=ids).delete())
            # A plain delete would look for case_extra_field_values in the public
            # schema, where it does not exist, so the rows are deleted directly
            qs = FieldTemplateField.objects.filter(field_def_id__in=ids)
            qs._raw_delete(qs.db)
        old = FieldTemplate.objects.filter(template_name=OLD_TEMPLATE_NAME).first()
        if old is not None:
            FieldTemplateField.objects.filter(template=old).update(template=tmpl)
            old.delete()
        FieldTemplateField.objects.filter(template=tmpl, field_key__in=KEPT).update(
            field_config=None)

    for group in OPTION_GROUPS:
        OptionValue.objects.filter(option_group=group).delete()

    # Labels, order and what opens what, as 0148 and 0282 left them
    for name in ('0148_prohibition_extra_fields', '0282_prohibition_liquor_other'):
        importlib.import_module(f'apps.crimetab.migrations.{name}').forwards(apps, schema_editor)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Forwards deletes nothing: the replaced fields move to an unused template '
        'with their answers. Backwards deletes the fields this migration adds, '
        'with their saved answers; no other case data.'
    )

    dependencies = [
        ('crimetab', '0282_prohibition_liquor_other'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
