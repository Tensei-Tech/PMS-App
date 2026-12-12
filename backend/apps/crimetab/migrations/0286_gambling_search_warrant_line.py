from django.db import migrations

"""
Migration 0286: Gambling's Search Warrant on one line (data only)

The "Search Warrant" section of "Gambling Extra Fields" becomes one line:
the Search Warrant pill, then Issued By and Spot, shown once the pill is
ticked.

- Issued By — Name (gmb_warrant_issued_by_name) leaves the form: it moves
  to "Gambling Extra Fields (old)", which no category uses, so names
  already saved stay in case_extra_field_values.
- Issued By — Designation is now "Issued By", a dropdown of SDPO, ACP,
  DCP and Other, shown when the pill is ticked.
- Other: the name is typed in the Issued By box itself, saved in the new
  field gmb_warrant_issued_by_other (shown when Issued By is Other).
- Spot is a dropdown of Open and Close, shown when the pill is ticked.

Backwards puts everything back as 0149 left it. Idempotent.
"""

TEMPLATE_NAME = 'Gambling Extra Fields'
OLD_TEMPLATE_NAME = 'Gambling Extra Fields (old)'
SECTION = 'Search Warrant'
PILL = 'gmb_warrant_type'
PILL_VALUE = 'Search Warrant'
NAME = 'gmb_warrant_issued_by_name'
ISSUED_BY = 'gmb_warrant_issued_by_designation'
OTHER = 'gmb_warrant_issued_by_other'
SPOT = 'gmb_spot_type'
ISSUERS = 'gambling_warrant_issuers'
SPOTS = 'gambling_spot_types'


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    OptionValue = apps.get_model('crimetab', 'OptionValue')

    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return

    for i, value in enumerate(['SDPO', 'ACP', 'DCP', 'Other'], 1):
        OptionValue.objects.update_or_create(
            option_group=ISSUERS, option_value=value,
            defaults={'display_order': i * 10, 'is_active': True})
    for i, value in enumerate(['Open', 'Close'], 1):
        OptionValue.objects.update_or_create(
            option_group=SPOTS, option_value=value,
            defaults={'display_order': i * 10, 'is_active': True})

    old, _ = FieldTemplate.objects.get_or_create(
        template_name=OLD_TEMPLATE_NAME, defaults={'store_values_in_table': True})
    FieldTemplateField.objects.filter(template=tmpl, field_key=NAME).update(template=old)

    FieldTemplateField.objects.filter(template=tmpl, field_key=ISSUED_BY).update(
        field_label='Issued By', field_type='dropdown',
        depends_on_field_key=PILL, depends_on_value=PILL_VALUE)
    FieldTemplateField.objects.filter(template=tmpl, field_key=SPOT).update(
        field_type='dropdown',
        depends_on_field_key=PILL, depends_on_value=PILL_VALUE)

    issued = FieldTemplateField.objects.filter(template=tmpl, field_key=ISSUED_BY).first()
    FieldTemplateField.objects.update_or_create(
        template=tmpl, field_key=OTHER,
        defaults={
            'field_label': 'Other designation',
            'field_source': 'custom',
            'field_type': 'text',
            'is_required': False,
            'section': SECTION,
            'display_order': (issued.display_order if issued else 2012),
            'options_source': None,
            'depends_on_field_key': ISSUED_BY,
            'depends_on_value': 'Other',
            'parent_field_key': '',
        })


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    OptionValue = apps.get_model('crimetab', 'OptionValue')

    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return

    FieldTemplateField.objects.filter(template=tmpl, field_key=OTHER).delete()
    old = FieldTemplate.objects.filter(template_name=OLD_TEMPLATE_NAME).first()
    if old is not None:
        FieldTemplateField.objects.filter(template=old, field_key=NAME).update(template=tmpl)
        if not FieldTemplateField.objects.filter(template=old).exists():
            old.delete()

    FieldTemplateField.objects.filter(template=tmpl, field_key=ISSUED_BY).update(
        field_label='Issued By — Designation', field_type='radio',
        depends_on_field_key=None, depends_on_value=None)
    FieldTemplateField.objects.filter(template=tmpl, field_key=SPOT).update(
        field_type='radio', depends_on_field_key=None, depends_on_value=None)

    OptionValue.objects.filter(option_group=ISSUERS, option_value__in=['DCP', 'Other']).delete()
    for i, value in enumerate(['Close', 'Open'], 1):
        OptionValue.objects.filter(option_group=SPOTS, option_value=value).update(
            display_order=i * 10)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0285_gambling_labels_without_numbers'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
