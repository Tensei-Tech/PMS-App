from django.db import migrations

"""
Migration 0254: Attempt to Murder injured persons are a list (data only)

"Attempt to Murder Extra Fields" (0142): the Injured Person Details fields
become the columns of a new list, atm_injured_persons ("Injured Persons"):
one compact card per injured person, five fields per line (field_config
card_columns 5), Add / Remove in the card heading.

"Same as complainant" (atm_same_as_complainant) becomes a tick in a card's
heading (field_config header_tick): it can be ticked on one card only, and
ticking copies the complainant's name, age, gender, occupation, mobile,
Aadhaar, PAN, religion and caste into that card.

Saved answers do not move: answers of a list's columns are rows of
case_extra_field_values by row_no, and the existing ones are row 0, so they
are the first injured person. On 2026-12-01 three such answers were saved.

Backwards removes the list and puts the fields back on their own. Idempotent.
"""

TEMPLATE_NAME = 'Attempt to Murder Extra Fields'
SECTION = 'Injured Person Details'
GROUP_KEY = 'atm_injured_persons'
TICK_KEY = 'atm_same_as_complainant'
PARTS = ['name', 'age', 'gender', 'occupation', 'mobile', 'aadhaar', 'pan', 'religion', 'caste']
CHILD_KEYS = [TICK_KEY] + [f'atm_injured_{p}' for p in PARTS]
GROUP_CONFIG = {
    'card_columns': 5,
    'start_with_one_row': True,
    'header_tick': {
        'field': TICK_KEY,
        'copy': {f'atm_injured_{p}': f'complainant_{p}' for p in PARTS},
    },
}


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    group, _ = FieldTemplateField.objects.get_or_create(
        template=tmpl, field_key=GROUP_KEY,
        defaults={'field_source': 'custom', 'is_required': False,
                  'field_label': 'Injured Persons', 'field_type': 'repeating_group',
                  'section': SECTION, 'display_order': 2004})
    group.field_label = 'Injured Persons'
    group.field_type = 'repeating_group'
    group.section = SECTION
    group.display_order = 2004
    group.is_required = False
    group.parent_field_key = ''
    group.depends_on_field_key = None
    group.depends_on_value = None
    group.options_source = None
    group.field_config = dict(GROUP_CONFIG)
    group.save()
    FieldTemplateField.objects.filter(template=tmpl, field_key__in=CHILD_KEYS).update(
        parent_field_key=GROUP_KEY)


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    FieldTemplateField.objects.filter(template=tmpl, field_key__in=CHILD_KEYS).update(
        parent_field_key='')
    # The list holds no answers of its own (its columns do), so a direct
    # delete is safe; a plain delete would look for case_extra_field_values in
    # the public schema, where it does not exist
    qs = FieldTemplateField.objects.filter(template=tmpl, field_key=GROUP_KEY)
    qs._raw_delete(qs.db)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0253_attempt_to_murder_no_postmortem_fsl'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
