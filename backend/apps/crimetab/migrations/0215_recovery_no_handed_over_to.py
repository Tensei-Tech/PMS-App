from django.db import migrations

"""
Migration 0215: Recovery details without "Handed Over To" (data only)

The Recovery details panel of a recovered stolen item no longer asks who the
property was handed over to: theft_who_gave_it (Theft) and rd_handed_over_to
(Robbery / Dacoity) are removed. On 2026-11-27 no case had a saved value for
either. The panel then reads, on one line: Recovery Date, Recovered From,
Recovered Value (₹), Returned to Owner.

Backwards recreates both fields as 0206 made them. Idempotent.
"""

# key: (template, stolen list, section, order)
REMOVED = {
    'theft_who_gave_it': ('Property / Theft Extra Template', 'theft_stolen_props',
                          'Stolen Property Details', 2095),
    'rd_handed_over_to': ('Robbery / Dacoity Extra Fields', 'rd_stolen_props',
                          'Stolen Property List', 2045),
}
LABEL = 'Handed Over To'


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for key, (tmpl, *_rest) in REMOVED.items():
        FieldTemplateField.objects.filter(template__template_name=tmpl, field_key=key).delete()


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for key, (tmpl_name, parent, section, order) in REMOVED.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        FieldTemplateField.objects.get_or_create(
            template=tmpl, field_key=key,
            defaults={'field_label': LABEL, 'field_source': 'custom', 'field_type': 'text',
                      'is_required': False, 'section': section, 'display_order': order,
                      'parent_field_key': parent, 'field_config': {'part': 'recovery'}},
        )


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes two form-config rows (theft_who_gave_it, rd_handed_over_to); on 2026-11-27 '
        'no case had a saved value for either. Backwards recreates them.'
    )

    dependencies = [
        ('crimetab', '0214_recovered_property_in_stolen_rows'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
