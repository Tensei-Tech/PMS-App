import importlib

from django.db import migrations

"""
Migration 0207: Recovered Property under its own heading (data only)

0206 drew Recovered Property inside the stolen property list. It is now a
section of its own again (its own tab), where the old recovered sections were:
Theft "Recovered Property Details" (order 2088), Robbery / Dacoity "Recovered
Property List" (order 2060).

Each template gets one field there, theft_recovered_view / rd_recovered_view:
a repeating_group with field_config {"layout": "recovery_of", "source": <the
stolen list>}. It has no fields of its own and saves nothing: the form draws
the stolen list's Recovered Property register there, and the answers stay on
the stolen items (their recovery fields, 0206).

Backwards removes the two fields. Idempotent.
"""

M0203 = importlib.import_module('apps.crimetab.migrations.0203_stolen_property_one_line_per_type')

# template: (view key, source list, section, order)
VIEWS = {
    M0203.THEFT: ('theft_recovered_view', M0203.T_LIST, 'Recovered Property Details', 2088),
    M0203.ROBBERY: ('rd_recovered_view', M0203.R_LIST, 'Recovered Property List', 2060),
}
LABEL = 'Recovered Property'


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, (key, source, section, order) in VIEWS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        f, _ = FieldTemplateField.objects.get_or_create(
            template=tmpl, field_key=key,
            defaults={'field_label': LABEL, 'field_source': 'custom',
                      'field_type': 'repeating_group', 'is_required': False,
                      'section': section, 'display_order': order},
        )
        f.field_label, f.field_type, f.is_required = LABEL, 'repeating_group', False
        f.section, f.display_order = section, order
        f.parent_field_key = f.depends_on_field_key = f.depends_on_value = None
        f.options_source = None
        f.field_config = {'layout': 'recovery_of', 'source': source}
        f.save()


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, (key, *_rest) in VIEWS.items():
        FieldTemplateField.objects.filter(template__template_name=tmpl_name, field_key=key).delete()


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0206_recovered_property_from_stolen_items'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
