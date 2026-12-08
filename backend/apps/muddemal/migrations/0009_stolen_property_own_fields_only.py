from django.db import migrations

"""
Migration 0009: Stolen Property shows only its own fields again.

Undoes 0007's {"form_list": "theft_stolen_props"} on the Type of Property: its
Category-Specific Information is its own fields (Detailed Description,
Identification Marks, Seized Or Recovered From, Estimated Market Value,
Special Storage Instructions), without the Theft form's stolen property list.
"""

CATEGORY = 'STOLEN_PROPERTY'
FORM_LIST = 'theft_stolen_props'


def forwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    Category = apps.get_model('muddemal', 'MuddemalPropertyCategory')
    for cat in Category.objects.filter(category_code=CATEGORY):
        rules = dict(cat.applicable_property_rules or {})
        if rules.pop('form_list', None) is not None:
            cat.applicable_property_rules = rules
            cat.save(update_fields=['applicable_property_rules'])


def backwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    Category = apps.get_model('muddemal', 'MuddemalPropertyCategory')
    for cat in Category.objects.filter(category_code=CATEGORY):
        rules = dict(cat.applicable_property_rules or {})
        rules['form_list'] = FORM_LIST
        cat.applicable_property_rules = rules
        cat.save(update_fields=['applicable_property_rules'])


class Migration(migrations.Migration):

    dependencies = [
        ('muddemal', '0008_property_form_nav_labels'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
