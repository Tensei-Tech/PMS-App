from django.db import migrations

"""
Migration 0288: Gambling owner address "Same as Crime Spot address" (data only)

Adds a tick box to "House / Property Owner Details" of "Gambling Extra
Fields". Ticked, the owner's Address (gmb_owner_address) takes the Crime
Spot address (full_address) and follows it; the app reads the pair from
field_config (same_as_source / same_as_target) and shows the tick above the
Address box.

Backwards removes the tick box. Idempotent.
"""

TEMPLATE_NAME = 'Gambling Extra Fields'
SECTION = 'House / Property Owner Details'
KEY = 'gmb_owner_address_same_as_spot'


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    address = FieldTemplateField.objects.filter(template=tmpl, field_key='gmb_owner_address').first()
    FieldTemplateField.objects.update_or_create(
        template=tmpl, field_key=KEY,
        defaults={
            'field_label': 'Same as Crime Spot address',
            'field_source': 'custom',
            'field_type': 'checkbox',
            'is_required': False,
            'section': address.section if address else SECTION,
            'display_order': address.display_order if address else 2029,
            'options_source': None,
            'depends_on_field_key': None,
            'depends_on_value': None,
            'parent_field_key': '',
            'field_config': {
                'same_as_source': 'full_address',
                'same_as_target': 'gmb_owner_address',
            },
        })


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    FieldTemplateField.objects.filter(
        template__template_name=TEMPLATE_NAME, field_key=KEY).delete()


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0287_gambling_sections_without_letters'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
