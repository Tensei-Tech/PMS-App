from django.db import migrations

"""
Migration 0256: Tadipar form - no Sr. No. / Nickname, Mobile 10 digits, Gender dropdown (data only)

The Tadipar form's fields are rows of field_template_fields. The template(s) that
hold the Tadipar form are found by their field key `externed_name`, so no
template name is hard-coded. In those templates:

  * `sr_no` and `nickname` fields are removed (the form no longer shows them;
    values already saved in case records stay there, tadipar_records.sr_no /
    nickname stay empty for new records).
  * `mo_no` becomes type `mobile`: digits only, exactly 10 digits (the app
    draws and validates that type).
  * `gender` becomes a dropdown fed by /api/options/gender/ (Male, Female,
    Other, seeded into option_values here when missing).

Backwards puts the two fields back (Sr. No. as the auto sequence, Nickname as
text, both in the section of Externed Name) and returns Mobile / Gender to plain
text. Idempotent.
"""

ANCHOR_KEY = 'externed_name'
REMOVED = ('sr_no', 'nickname')
MOBILE_KEY = 'mo_no'
GENDER_KEY = 'gender'
GENDER_GROUP = 'gender'
GENDER_SOURCE = '/api/options/gender/'
GENDER_OPTIONS = ('Male', 'Female', 'Other')


def _tadipar_fields(apps):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    template_ids = list(
        FieldTemplateField.objects.filter(field_key=ANCHOR_KEY)
        .values_list('template_id', flat=True).distinct())
    return FieldTemplateField.objects.filter(template_id__in=template_ids), template_ids


def forwards(apps, schema_editor):
    OptionValue = apps.get_model('crimetab', 'OptionValue')
    for i, value in enumerate(GENDER_OPTIONS, 1):
        OptionValue.objects.get_or_create(
            option_group=GENDER_GROUP, option_value=value,
            defaults={'display_order': i * 10, 'is_active': True})

    fields, _ = _tadipar_fields(apps)
    fields.filter(field_key__in=REMOVED).delete()
    fields.filter(field_key=MOBILE_KEY).update(field_type='mobile')
    fields.filter(field_key=GENDER_KEY).update(field_type='dropdown', options_source=GENDER_SOURCE)


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    fields, template_ids = _tadipar_fields(apps)
    fields.filter(field_key=MOBILE_KEY).update(field_type='text')
    fields.filter(field_key=GENDER_KEY).update(field_type='text', options_source=None)

    for template_id in template_ids:
        anchor = FieldTemplateField.objects.filter(
            template_id=template_id, field_key=ANCHOR_KEY).first()
        if anchor is None:
            continue
        FieldTemplateField.objects.get_or_create(
            template_id=template_id, field_key='sr_no',
            defaults={
                'field_label': 'Sr.no.', 'field_source': 'custom', 'field_type': 'text',
                'is_required': False, 'section': anchor.section,
                'display_order': max(anchor.display_order - 1, 0),
                'options_source': 'auto:sequence',
                'field_config': {'auto_generate': True, 'read_only': True, 'sequence_type': 'sr_no'},
            })
        FieldTemplateField.objects.get_or_create(
            template_id=template_id, field_key='nickname',
            defaults={
                'field_label': 'Nickname', 'field_source': 'custom', 'field_type': 'text',
                'is_required': False, 'section': anchor.section,
                'display_order': anchor.display_order + 2,
            })


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes two form-config rows (Tadipar fields sr_no and nickname) from field_template_fields, '
        'matched by the templates that hold externed_name. Case data in case_records.extra_fields and '
        'tadipar_records is not touched. Backwards recreates both fields.'
    )

    dependencies = [
        ('crimetab', '0255_attempt_to_murder_panchanama_ticks'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
