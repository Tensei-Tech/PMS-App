from django.db import migrations

"""
Migration 0282: "Other" in Seized Liquor for Prohibition (data only)

- The Seized Liquor checkbox field is labelled just "Seized Liquor"
  (no "(select all that apply)").
- "Other" is added to the liquor list (option group prohibition_liquor_types).
- Ticking "Other" shows "Specify Liquor Type" (text) and the same questions as
  the other liquors: Sample Taken, Total Seized in (ml / Liter), Total Seized
  Quantity, Destroyed Date.

Backwards puts the old label back, takes "Other" off the list and deletes the
new fields. Idempotent.
"""

TEMPLATE_NAME = 'Prohibition Extra Fields'
LIST_KEY = 'proh_liquor_types'
OPTION_GROUP = 'prohibition_liquor_types'
OTHER = 'Other'
OLD_LABEL = 'Seized Liquor (select all that apply)'
NEW_LABEL = 'Seized Liquor'
SECTION = 'Seized Liquor'
YES_NO = '/api/options/yes_no/'
UNITS = '/api/options/prohibition_quantity_units/'

# (label, key, type, display_order, options_source); orders sit after Foreign
# Liquor (2041-2044) and before Section 93 (2060).
NEW_FIELDS = [
    ('Specify Liquor Type', 'proh_other_name', 'text', 2050, None),
    ('Other Liquor: Sample Taken', 'proh_other_sample_taken', 'radio', 2051, YES_NO),
    ('Other Liquor: Total Seized in (ml / Liter)', 'proh_other_unit', 'radio', 2052, UNITS),
    ('Other Liquor: Total Seized Quantity', 'proh_other_quantity', 'number', 2053, None),
    ('Other Liquor: Destroyed Date', 'proh_other_destroyed_date', 'date', 2054, None),
]


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    OptionValue = apps.get_model('crimetab', 'OptionValue')

    OptionValue.objects.update_or_create(
        option_group=OPTION_GROUP, option_value=OTHER,
        defaults={'display_order': 40, 'is_active': True},
    )

    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    FieldTemplateField.objects.filter(template=tmpl, field_key=LIST_KEY).update(field_label=NEW_LABEL)

    for label, key, ftype, order, opt_src in NEW_FIELDS:
        FieldTemplateField.objects.update_or_create(
            template=tmpl,
            field_key=key,
            defaults={
                'field_label': label,
                'field_source': 'custom',
                'field_type': ftype,
                'is_required': False,
                'section': SECTION,
                'display_order': order,
                'options_source': opt_src,
                'depends_on_field_key': LIST_KEY,
                'depends_on_value': OTHER,
                'parent_field_key': '',
            },
        )


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    OptionValue = apps.get_model('crimetab', 'OptionValue')

    OptionValue.objects.filter(option_group=OPTION_GROUP, option_value=OTHER).delete()
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    FieldTemplateField.objects.filter(template=tmpl, field_key=LIST_KEY).update(field_label=OLD_LABEL)
    FieldTemplateField.objects.filter(template=tmpl, field_key__in=[f[1] for f in NEW_FIELDS]).delete()


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0281_multiple_victims'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
