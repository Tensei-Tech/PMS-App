from django.db import migrations

"""
Migration 0228: Robbery / Dacoity stolen vehicle asks only Type of Vehicle
(data only)

A Vehicle line of the Robbery / Dacoity stolen property list no longer asks
for Engine Number, Chassis Number, Registration Number, Unique Identification
Mark, Photo or Ownership Document: the six fields are removed. On 2026-12-01
no case had a saved value for any of them. The vehicle line then reads Type
of Vehicle (plus the name, value and recovery boxes every item has).

Backwards recreates the six fields as they were. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
LIST = 'rd_stolen_props'
YES_NO = '/api/options/yes_no/'

# key: (label, type, display_order, options_source)
REMOVED = {
    'rd_vehicle_engine_number': ('1. Engine Number', 'text', 2020, None),
    'rd_vehicle_chassis_number': ('2. Chassis Number', 'text', 2021, None),
    'rd_vehicle_reg_number': ('3. Registration Number', 'text', 2022, None),
    'rd_vehicle_unique_mark': ('4. Unique Identification Mark', 'text', 2023, None),
    'rd_vehicle_photo': ('Photo (vehicle photograph available?)', 'checkbox', 2024, YES_NO),
    'rd_vehicle_ownership_doc': ('Ownership Document (RC / Insurance verified?)', 'checkbox', 2025,
                                 YES_NO),
}


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    FieldTemplateField.objects.filter(
        template__template_name=TEMPLATE, field_key__in=list(REMOVED)).delete()


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    lst = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=LIST).first()
    if lst is None:
        return
    for key, (label, ftype, order, options) in REMOVED.items():
        FieldTemplateField.objects.get_or_create(
            template_id=lst.template_id, field_key=key,
            defaults={'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                      'is_required': False, 'section': lst.section, 'display_order': order,
                      'parent_field_key': LIST, 'depends_on_field_key': 'rd_property_types',
                      'depends_on_value': 'Vehicle', 'options_source': options,
                      'field_config': {}},
        )


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes six form-config rows (rd_vehicle_engine_number, rd_vehicle_chassis_number, '
        'rd_vehicle_reg_number, rd_vehicle_unique_mark, rd_vehicle_photo, '
        'rd_vehicle_ownership_doc); on 2026-12-01 no case had a saved value for them. '
        'Backwards recreates them.'
    )

    dependencies = [
        ('crimetab', '0227_stolen_property_animal_picker'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
