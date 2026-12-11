"""Saves the Muddemal rules (statuses each event gives, category keywords,
case-form fields, custody room, pending table, Add Property access) as
settings, so they are edited in muddemal_configs instead of the code.
A setting already saved is left as it is."""
import copy

from django.db import migrations

DESCRIPTIONS = {
    'status_rules': 'Status names by role, the status each event gives, and the status groups',
    'category_inference': 'Keywords per property type for property copied from cases; types needing FSL',
    'case_links': 'Case-form fields Muddemal reads: FSL / CA Send, destroyed dates, CC/ST number',
    'pending_table': "Rows of the Pending tab's table",
    'access': 'Who does not get the Add Property button',
    'custody': 'The Muddemal room and the movement that puts property in it',
}


def save_settings(apps, schema_editor):
    from apps.muddemal.services.settings_service import DEFAULTS
    Config = apps.get_model('muddemal', 'MuddemalConfig')
    for key, value in DEFAULTS.items():
        Config.objects.get_or_create(config_key=key, defaults={
            'config_value': copy.deepcopy(value), 'description': DESCRIPTIONS.get(key, '')})


def remove_settings(apps, schema_editor):
    apps.get_model('muddemal', 'MuddemalConfig').objects.filter(config_key__in=list(DESCRIPTIONS)).delete()


class Migration(migrations.Migration):
    dependencies = [('muddemal', '0013_remove_category_specific_section')]
    operations = [migrations.RunPython(save_settings, remove_settings)]
