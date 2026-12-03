import importlib

from django.db import migrations

"""
Migration 0260: Relation to Accused moves from the Victims tab to the
Accused cards (data)

"Relation to Accused" (caw_relation_to_accused) and its "Other Relation
(type)" follow-up (caw_relation_other) are deleted from "Crime Against Women
Extra Fields", with their saved answers (case_extra_field_values rows, in
every state schema). Every Accused card, in every crime form, now asks
"Relation to Victim" itself (same list, victim_accused_relations), saved on
each accused as relation / relation_other. The Victims tab then reads:
    Name | Age | Gender | Occupation
    Mobile | Religion | Caste
    Address

Backwards recreates the two fields as 0115 made them, in section
"CAW - Victims" (0258); deleted answers do not come back. Idempotent.
"""

TEMPLATE_NAME = 'Crime Against Women Extra Fields'
SECTION = 'CAW - Victims'
REMOVED = ['caw_relation_to_accused', 'caw_relation_other']

_each_schema = importlib.import_module(
    'apps.crimetab.migrations.0167_ad_yes_no_to_checkboxes'
)._each_schema


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    CaseExtraFieldValue = apps.get_model('crimetab', 'CaseExtraFieldValue')
    field_ids = list(FieldTemplateField.objects.filter(
        template__template_name=TEMPLATE_NAME, field_key__in=REMOVED,
    ).values_list('field_def_id', flat=True))
    if not field_ids:
        return
    _each_schema(schema_editor, lambda: CaseExtraFieldValue.objects.filter(
        field_def_id__in=field_ids).delete())
    # A plain delete would look for case_extra_field_values in the public
    # schema, where it does not exist, so the rows are deleted directly
    qs = FieldTemplateField.objects.filter(field_def_id__in=field_ids)
    qs._raw_delete(qs.db)


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    m0115 = importlib.import_module(
        'apps.crimetab.migrations.0115_crime_against_women_extra_fields')
    for label, key, ftype, _section, order, options, parent, depends in m0115.FIELDS:
        if key in REMOVED:
            FieldTemplateField.objects.get_or_create(
                template=tmpl, field_key=key,
                defaults={
                    'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                    'is_required': False, 'section': SECTION, 'display_order': order,
                    'options_source': options, 'parent_field_key': parent,
                    'depends_on_field_key': depends[0] if depends else None,
                    'depends_on_value': depends[1] if depends else None,
                },
            )


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes two CAW form-config fields (caw_relation_to_accused, '
        'caw_relation_other) and their saved answers in case_extra_field_values; the '
        'relation is now asked on each Accused card. Applied on the shared DB '
        '2026-12-03: both fields gone, no answers left for them. Backwards recreates '
        'the fields; deleted answers do not come back.'
    )

    dependencies = [
        ('crimetab', '0259_caw_no_age_proof'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
