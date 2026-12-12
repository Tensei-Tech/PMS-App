"""Saves two more Muddemal settings: case_readers (where each module keeps
its property in the case JSON, read by auto-fetch) and analytics (the
Analytics page's category summaries, pending counts, day limits and
cards). A setting already saved is left as it is."""
import copy

from django.db import migrations

NEW = {
    'case_readers': "Where each module keeps its property in the case JSON (auto-fetch)",
    'analytics': "Analytics page: category summaries, pending counts, day limits, section C cards",
}


def save_settings(apps, schema_editor):
    from apps.muddemal.services.settings_service import DEFAULTS
    Config = apps.get_model('muddemal', 'MuddemalConfig')
    for key, description in NEW.items():
        Config.objects.get_or_create(config_key=key, defaults={
            'config_value': copy.deepcopy(DEFAULTS[key]), 'description': description})


def remove_settings(apps, schema_editor):
    apps.get_model('muddemal', 'MuddemalConfig').objects.filter(config_key__in=list(NEW)).delete()


class Migration(migrations.Migration):
    dependencies = [('muddemal', '0015_dynamic_lists')]
    operations = [migrations.RunPython(save_settings, remove_settings)]
