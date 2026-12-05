import importlib

from django.db import migrations

"""
Migration 0258: Crime Against Women "Victims" tab (data)

In "Crime Against Women Extra Fields" (0115):
  - section "CAW - Victim Details" is renamed "CAW - Victims" (the tab shows
    "Victims"; the form drops the "CAW - " prefix);
  - its labels lose the leading "Victim ": Victim Name -> Name, Victim Age ->
    Age, ... Victim Address -> Address;
  - Victim Aadhaar (caw_victim_aadhaar) and Victim PAN (caw_victim_pan) are
    deleted, with their saved answers (case_extra_field_values rows, in every
    state schema).

Backwards renames the section back, puts "Victim " back on the labels and
recreates the two fields as 0115 made them; deleted answers do not come
back. Idempotent.
"""

TEMPLATE_NAME = 'Crime Against Women Extra Fields'
OLD_SECTION = 'CAW - Victim Details'
NEW_SECTION = 'CAW - Victims'
PREFIX = 'Victim '
REMOVED = ['caw_victim_aadhaar', 'caw_victim_pan']

_each_schema = importlib.import_module(
    'apps.crimetab.migrations.0167_ad_yes_no_to_checkboxes'
)._each_schema


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    CaseExtraFieldValue = apps.get_model('crimetab', 'CaseExtraFieldValue')
    fields = FieldTemplateField.objects.filter(template__template_name=TEMPLATE_NAME)

    field_ids = list(fields.filter(field_key__in=REMOVED)
                     .values_list('field_def_id', flat=True))
    if field_ids:
        _each_schema(schema_editor, lambda: CaseExtraFieldValue.objects.filter(
            field_def_id__in=field_ids).delete())
        # A plain delete would look for case_extra_field_values in the public
        # schema, where it does not exist, so the rows are deleted directly
        qs = FieldTemplateField.objects.filter(field_def_id__in=field_ids)
        qs._raw_delete(qs.db)

    for f in fields.filter(section__in=[OLD_SECTION, NEW_SECTION]):
        label = f.field_label
        if label.startswith(PREFIX) and len(label) > len(PREFIX):
            label = label[len(PREFIX):]
        if (f.section, f.field_label) != (NEW_SECTION, label):
            f.section = NEW_SECTION
            f.field_label = label
            f.save(update_fields=['section', 'field_label'])


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    m0115 = importlib.import_module(
        'apps.crimetab.migrations.0115_crime_against_women_extra_fields')
    original = {key: label for label, key, *_ in m0115.FIELDS}

    for f in FieldTemplateField.objects.filter(template=tmpl, section=NEW_SECTION):
        f.section = OLD_SECTION
        if original.get(f.field_key, '').startswith(PREFIX):
            f.field_label = original[f.field_key]
        f.save(update_fields=['section', 'field_label'])

    for label, key, ftype, section, order, options, parent, depends in m0115.FIELDS:
        if key in REMOVED:
            FieldTemplateField.objects.get_or_create(
                template=tmpl, field_key=key,
                defaults={
                    'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                    'is_required': False, 'section': section, 'display_order': order,
                    'options_source': options, 'parent_field_key': parent,
                    'depends_on_field_key': depends[0] if depends else None,
                    'depends_on_value': depends[1] if depends else None,
                },
            )


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes two CAW form-config fields (caw_victim_aadhaar, caw_victim_pan) and '
        'their saved answers in case_extra_field_values; no other case data. Applied '
        'on the shared DB 2026-12-03: both fields gone, no answers left for them. '
        'Backwards recreates the fields; deleted answers do not come back.'
    )

    dependencies = [
        ('crimetab', '0257_nc_non_applicant_open_four_per_line'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
