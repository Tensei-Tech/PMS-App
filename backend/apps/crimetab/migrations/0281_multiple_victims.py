import importlib

from django.db import migrations

"""
Migration 0281: several victims in POCSO and Crime Against Women (data only)

The victim fields of "POCSO - Victim Details" (POCSO Extra Fields) and
"CAW - Victims" (Crime Against Women Extra Fields) become the fields of one
repeating list per template, "Victims" (pocso_victims / caw_victims): the form
shows one card per victim, folds the others when a victim is added, and puts a
blue "Add victim" button under them.

Saved answers stay where they are: a single answer is already stored as row 0
of case_extra_field_values, which is the first victim of the list.

Backwards takes the fields out of the list again and deletes the answers of
every victim after the first (row_no > 0), in every state schema, since a
single field holds one victim. Idempotent.
"""

GROUPS = [
    # (template, victim sections (current name first), list key)
    ('POCSO Extra Fields', ['POCSO - Victim Details'], 'pocso_victims'),
    # 0258 renamed "CAW - Victim Details" to "CAW - Victims"
    ('Crime Against Women Extra Fields', ['CAW - Victims', 'CAW - Victim Details'],
     'caw_victims'),
]


def _config(list_key):
    name_key = list_key[:-1] + '_name'  # pocso_victim_name / caw_victim_name
    return {
        'card_columns': 5,
        'start_with_one_row': True,
        'fold_on_add': True,
        'add_label': 'Add victim',
        'title_field': name_key,
        'hide_label': True,
    }


_each_schema = importlib.import_module(
    'apps.crimetab.migrations.0167_ad_yes_no_to_checkboxes'
)._each_schema


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for template_name, sections, list_key in GROUPS:
        tmpl = FieldTemplate.objects.filter(template_name=template_name).first()
        if tmpl is None:
            continue
        victims = FieldTemplateField.objects.filter(template=tmpl, section__in=sections).exclude(
            field_key=list_key).exclude(field_type='repeating_group')
        orders = [f.display_order for f in victims if f.display_order is not None]
        group, _ = FieldTemplateField.objects.get_or_create(
            template=tmpl, field_key=list_key,
            defaults={
                'field_label': 'Victims', 'field_source': 'custom',
                'field_type': 'repeating_group', 'is_required': False,
                'section': victims.first().section if victims.exists() else sections[0],
                'display_order': (min(orders) - 1) if orders else 1,
            },
        )
        if group.field_config != _config(list_key):
            group.field_config = _config(list_key)
            group.save(update_fields=['field_config'])
        victims.filter(parent_field_key__isnull=True).update(parent_field_key=list_key)
        victims.filter(parent_field_key='').update(parent_field_key=list_key)


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    CaseExtraFieldValue = apps.get_model('crimetab', 'CaseExtraFieldValue')
    for template_name, _sections, list_key in GROUPS:
        kids = FieldTemplateField.objects.filter(
            template__template_name=template_name, parent_field_key=list_key)
        kid_ids = list(kids.values_list('field_def_id', flat=True))
        if kid_ids:
            _each_schema(schema_editor, lambda ids=kid_ids: CaseExtraFieldValue.objects.filter(
                field_def_id__in=ids, row_no__gt=0).delete())
        kids.update(parent_field_key=None)
        group = FieldTemplateField.objects.filter(
            template__template_name=template_name, field_key=list_key)
        group._raw_delete(group.db)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0280_dacoity_robbery_no_cause_of_death'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
