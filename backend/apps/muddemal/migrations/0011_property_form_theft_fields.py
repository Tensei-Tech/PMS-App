import copy

from django.db import migrations

"""
Migration 0011: Type of Property and General and Valuation Details are the
Theft form's Stolen Property fields.

The two sections of the `property_form` config show the fields of the Theft
form's stolen property list (crimetab FieldTemplateField 'theft_stolen_props'),
read from the database, so both forms are set up in one place:

  Type of Property               the list's Type of Property dropdown (Precious
                                 Metal / Jewellery, Vehicle, Cash, ...) and its
                                 "Other Property Type"
  General and Valuation Details  the rest of the list's fields for the picked
                                 type: name (note / animal / wire ... pickers),
                                 metal, description, value, vehicle type and
                                 details, note count x note = total. Not the
                                 Recovered Property part.

Section keys:
  form_list           the list whose fields the section shows
  form_list_keys      only these of its fields; without it, the fields no
                      other section names
  form_list_required  of those, the ones that must be filled in

The answers are kept as one item of that list in extra_fields
({"theft_stolen_props": [{...}]}), as the Theft form keeps them. Description
and Total Value are filled from the item's name and value. The Muddemal
category is kept, hidden, as Stolen Property.

Backwards puts back both sections as they were.
"""

FORM_LIST = 'theft_stolen_props'

CATEGORY_SECTION = {
    'key': 'category',
    'title': 'Type of Property',
    'kind': 'fields',
    'form_list': FORM_LIST,
    'form_list_keys': ['theft_types', 'theft_type_other'],
    'form_list_required': ['theft_types'],
    'fields': [
        {'key': 'category_code', 'label': 'Select Type of Property', 'type': 'category',
         'store': 'column', 'default': 'STOLEN_PROPERTY', 'hidden': True},
    ],
}

GENERAL_SECTION = {
    'key': 'general',
    'title': 'General and Valuation Details',
    'kind': 'fields',
    'form_list': FORM_LIST,
    'fields': [],
}

NEW = {'category': CATEGORY_SECTION, 'general': GENERAL_SECTION}


def _configs(apps):
    MuddemalConfig = apps.get_model('muddemal', 'MuddemalConfig')
    return MuddemalConfig.objects.filter(config_key='property_form')


def forwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    for config in _configs(apps):
        form = dict(config.config_value or {})
        sections = []
        for s in form.get('sections') or []:
            key = s.get('key') if isinstance(s, dict) else None
            if key in NEW:
                new = copy.deepcopy(NEW[key])
                new['before_0011'] = {k: v for k, v in s.items() if k != 'before_0011'}
                sections.append(new)
            else:
                sections.append(s)
        form['sections'] = sections
        config.config_value = form
        config.save(update_fields=['config_value'])


def backwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    for config in _configs(apps):
        form = dict(config.config_value or {})
        form['sections'] = [
            s['before_0011'] if isinstance(s, dict) and isinstance(s.get('before_0011'), dict) else s
            for s in form.get('sections') or []
        ]
        config.config_value = form
        config.save(update_fields=['config_value'])


class Migration(migrations.Migration):

    dependencies = [
        ('muddemal', '0010_category_fields_from_other'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
