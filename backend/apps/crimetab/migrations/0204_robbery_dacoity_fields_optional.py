from django.db import migrations

"""
Migration 0204: no required fields in Theft and Robbery / Dacoity (data only)

The stolen property register shows no "*" and asks for nothing: every field
of "Property / Theft Extra Template" and "Robbery / Dacoity Extra Fields" is
optional. On 2026-11-26 only Robbery / Dacoity had required fields (the nine
in REQUIRED_BEFORE); Theft had none.

Backwards makes those nine required again. Idempotent.
"""

TEMPLATES = ('Property / Theft Extra Template', 'Robbery / Dacoity Extra Fields')
ROBBERY = 'Robbery / Dacoity Extra Fields'
REQUIRED_BEFORE = (
    'rd_stolen_name', 'rd_ornament_name', 'rd_ornament_metal', 'rd_ornament_value',
    'rd_vehicle_engine_number', 'rd_vehicle_chassis_number', 'rd_vehicle_reg_number',
    'rd_cash_total', 'rd_recovered_name',
)


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    FieldTemplateField.objects.filter(
        template__template_name__in=TEMPLATES, is_required=True).update(is_required=False)


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    FieldTemplateField.objects.filter(
        template__template_name=ROBBERY, field_key__in=REQUIRED_BEFORE).update(is_required=True)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0203_stolen_property_one_line_per_type'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
