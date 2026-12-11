from django.db import migrations

"""
Migration 0013: the Add / Edit Property form has no Category-Specific
Information tab.

The `property_form` config's category_fields section is taken out; the app
then neither shows nor sends a type's own fields (Detailed Description,
Identification Marks, Seized Or Recovered From, Estimated Market Value,
Special Storage Instructions). The field definitions stay in the database.
Remarks, an untitled section, now joins the Type of Property tab.

The removed section is kept in the config under 'before_0013'; backwards
puts it back in its place.
"""

STASH = 'before_0013'


def _configs(apps):
    MuddemalConfig = apps.get_model('muddemal', 'MuddemalConfig')
    return MuddemalConfig.objects.filter(config_key='property_form')


def forwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    for config in _configs(apps):
        form = dict(config.config_value or {})
        sections = list(form.get('sections') or [])
        removed = [
            {'index': i, 'section': s} for i, s in enumerate(sections)
            if isinstance(s, dict) and s.get('kind') == 'category_fields'
        ]
        if not removed:
            continue
        form[STASH] = removed
        form['sections'] = [
            s for s in sections if not (isinstance(s, dict) and s.get('kind') == 'category_fields')
        ]
        config.config_value = form
        config.save(update_fields=['config_value'])


def backwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    for config in _configs(apps):
        form = dict(config.config_value or {})
        removed = form.pop(STASH, None)
        if not isinstance(removed, list):
            continue
        sections = list(form.get('sections') or [])
        for item in sorted(removed, key=lambda r: r['index']):
            sections.insert(min(item['index'], len(sections)), item['section'])
        form['sections'] = sections
        config.config_value = form
        config.save(update_fields=['config_value'])


class Migration(migrations.Migration):

    dependencies = [
        ('muddemal', '0012_property_type_theft_widget'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
