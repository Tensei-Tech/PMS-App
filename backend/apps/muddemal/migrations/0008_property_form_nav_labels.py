from django.db import migrations

"""
Migration 0008: words of the property form's tab bar.

The Add / Edit Property form shows its sections as tabs, like the common case
form, with Previous / Next buttons and a "Section x of y" progress line. Their
words go into the `property_form` config with the rest of the form's words.
"""

NAV_LABELS = {
    'previous': 'Previous',
    'next': 'Next',
    'section_progress': 'Section {done} of {total}',
}


def forwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    MuddemalConfig = apps.get_model('muddemal', 'MuddemalConfig')
    for config in MuddemalConfig.objects.filter(config_key='property_form'):
        value = dict(config.config_value or {})
        for key, text in NAV_LABELS.items():
            value.setdefault(key, text)  # keep words already set up there
        config.config_value = value
        config.save(update_fields=['config_value'])


def backwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    MuddemalConfig = apps.get_model('muddemal', 'MuddemalConfig')
    for config in MuddemalConfig.objects.filter(config_key='property_form'):
        value = dict(config.config_value or {})
        for key in NAV_LABELS:
            value.pop(key, None)
        config.config_value = value
        config.save(update_fields=['config_value'])


class Migration(migrations.Migration):

    dependencies = [
        ('muddemal', '0007_stolen_property_uses_theft_list'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
