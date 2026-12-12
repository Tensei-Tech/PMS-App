import copy

from django.db import migrations

"""
Migration 0012: Type of Property is the Theft form's Stolen Property list,
drawn as the Theft form draws it.

The `property_form` config's Type of Property section gets
{"form_list_widget": true}: the form shows the Theft form's own list widget
for 'theft_stolen_props' (items grouped by type, "Add Stolen Property —
select type", each type's fields, Recovered / Returned). form_list_required
true: at least one item with a type.

That widget holds every field of the list, so General and Valuation Details
no longer shows them: its section is taken out (0011 had put the list's
fields there). Description and Total Value are filled from the items.

Section keys added:
  form_list_widget    draw the section's form_list with the case form's widget
  form_list_required  (with the widget) at least one item with a type

Backwards puts back both sections as 0011 left them.
"""

FORM_LIST = 'theft_stolen_props'

CATEGORY_SECTION = {
    'key': 'category',
    'title': 'Type of Property',
    'kind': 'fields',
    'form_list': FORM_LIST,
    'form_list_widget': True,
    'form_list_required': True,
    'fields': [
        {'key': 'category_code', 'label': 'Select Type of Property', 'type': 'category',
         'store': 'column', 'default': 'STOLEN_PROPERTY', 'hidden': True},
    ],
}

STASH = 'before_0012'


def _configs(apps):
    MuddemalConfig = apps.get_model('muddemal', 'MuddemalConfig')
    return MuddemalConfig.objects.filter(config_key='property_form')


def forwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    for config in _configs(apps):
        form = dict(config.config_value or {})
        if form.get(STASH):
            continue  # already done
        old = list(form.get('sections') or [])
        sections = []
        for s in old:
            key = s.get('key') if isinstance(s, dict) else None
            if key == 'category':
                new = copy.deepcopy(CATEGORY_SECTION)
                if 'before_0011' in s:
                    new['before_0011'] = s['before_0011']
                sections.append(new)
            elif key == 'general':
                continue
            else:
                sections.append(s)
        form[STASH] = old
        form['sections'] = sections
        config.config_value = form
        config.save(update_fields=['config_value'])


def backwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    for config in _configs(apps):
        form = dict(config.config_value or {})
        old = form.pop(STASH, None)
        if isinstance(old, list):
            form['sections'] = old
        config.config_value = form
        config.save(update_fields=['config_value'])


class Migration(migrations.Migration):

    dependencies = [
        ('muddemal', '0011_property_form_theft_fields'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
