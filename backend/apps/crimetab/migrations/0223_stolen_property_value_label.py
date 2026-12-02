from django.db import migrations

"""
Migration 0223: stolen items' "Value of Ornament (₹)" is labelled "Value (₹)"
(data only), like the other types' value box

- "Property / Theft Extra Template": theft_ornament_value
- "Robbery / Dacoity Extra Fields": rd_ornament_value
Label only. Backwards puts the old labels back. Idempotent.
"""

NEW_LABEL = 'Value (₹)'
# template: (key, old label)
PLANS = {
    'Property / Theft Extra Template': ('theft_ornament_value', 'Value of Ornament (₹)'),
    'Robbery / Dacoity Extra Fields': ('rd_ornament_value', '3. Value of Ornament (₹)'),
}


def _relabel(apps, new):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, (key, old) in PLANS.items():
        FieldTemplateField.objects.filter(
            template__template_name=tmpl_name, field_key=key,
        ).update(field_label=NEW_LABEL if new else old)


def forwards(apps, schema_editor):
    _relabel(apps, True)


def backwards(apps, schema_editor):
    _relabel(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0222_stolen_property_returned_other'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
