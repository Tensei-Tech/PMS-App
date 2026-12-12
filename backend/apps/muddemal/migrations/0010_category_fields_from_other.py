from django.db import migrations

"""
Migration 0010: every Type of Property shows the same Category-Specific fields.

The `property_form` config's category fields section gets
{"fields_from": "OTHER"}: whatever type is picked, the form shows the fields
set up for OTHER (Detailed Description, Identification Marks, Seized Or
Recovered From, Estimated Market Value, Special Storage Instructions).
Each type's own field definitions stay in the database, unused, and come
back by removing `fields_from` (or migrating back).
"""

FIELDS_FROM = 'OTHER'


def _set(apps, value):
    MuddemalConfig = apps.get_model('muddemal', 'MuddemalConfig')
    for config in MuddemalConfig.objects.filter(config_key='property_form'):
        form = dict(config.config_value or {})
        sections = []
        for section in form.get('sections') or []:
            section = dict(section)
            if section.get('kind') == 'category_fields':
                if value is None:
                    section.pop('fields_from', None)
                else:
                    section['fields_from'] = value
            sections.append(section)
        form['sections'] = sections
        config.config_value = form
        config.save(update_fields=['config_value'])


def forwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    _set(apps, FIELDS_FROM)


def backwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    _set(apps, None)


class Migration(migrations.Migration):

    dependencies = [
        ('muddemal', '0009_stolen_property_own_fields_only'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
