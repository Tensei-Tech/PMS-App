from django.db import migrations

"""
Migration 0213: Robbery / Dacoity Injured Person without PAN (data only)

The Injured Person card no longer asks for PAN (rd_injured_pan): the field is
removed. On 2026-11-27 no case had a saved value for it. The card then reads,
four per line: Name, Age, Gender, Mobile / Aadhaar, Person Died?, Inquest
Panchanama, Exhumation Panchanama (the last two after Person Died? is ticked).

Backwards recreates the field after Aadhaar. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
INJURED = 'rd_injured_persons'
PAN = 'rd_injured_pan'
AADHAAR = 'rd_injured_aadhaar'


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    FieldTemplateField.objects.filter(
        template__template_name=TEMPLATE, field_key=PAN).delete()


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    q = FieldTemplateField.objects.filter(template__template_name=TEMPLATE)
    lst = q.filter(field_key=INJURED).first()
    aadhaar = q.filter(field_key=AADHAAR).first()
    if lst is None:
        return
    FieldTemplateField.objects.get_or_create(
        template_id=lst.template_id, field_key=PAN,
        defaults={'field_label': 'PAN', 'field_source': 'custom', 'field_type': 'text',
                  'is_required': False, 'section': lst.section,
                  'display_order': (aadhaar.display_order + 1) if aadhaar else 2076,
                  'parent_field_key': INJURED, 'field_config': {}},
    )


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes one form-config row (rd_injured_pan); on 2026-11-27 no case had a saved '
        'value for it. Backwards recreates it.'
    )

    dependencies = [
        ('crimetab', '0212_robbery_deceased_address_one_column'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
