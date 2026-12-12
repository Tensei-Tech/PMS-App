from django.db import migrations

"""
Migration 0007: Stolen Property borrows the Theft form's stolen property list.

The Type of Property's applicable_property_rules gets {"form_list":
"theft_stolen_props"}: the Muddemal property form shows that list's type
picker (Any Metal, Mobile, Cattle, ...) and each type's fields, one item per
Muddemal property, set up in the same place as the Theft form.
"""

CATEGORY = 'STOLEN_PROPERTY'
FORM_LIST = 'theft_stolen_props'


def forwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    Category = apps.get_model('muddemal', 'MuddemalPropertyCategory')
    for cat in Category.objects.filter(category_code=CATEGORY):
        rules = dict(cat.applicable_property_rules or {})
        rules['form_list'] = FORM_LIST
        cat.applicable_property_rules = rules
        cat.save(update_fields=['applicable_property_rules'])


def backwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    Category = apps.get_model('muddemal', 'MuddemalPropertyCategory')
    for cat in Category.objects.filter(category_code=CATEGORY):
        rules = dict(cat.applicable_property_rules or {})
        rules.pop('form_list', None)
        cat.applicable_property_rules = rules
        cat.save(update_fields=['applicable_property_rules'])


class Migration(migrations.Migration):

    dependencies = [
        ('muddemal', '0006_property_form_layout'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
