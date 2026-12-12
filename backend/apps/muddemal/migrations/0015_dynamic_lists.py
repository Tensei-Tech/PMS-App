"""Statuses, disposal types and FSL results are no longer fixed lists in the
code (the status list setting is what counts), and three more settings are
saved: source_modules, category_icons, screen_text. The saved status_rules
also learns the disposal labels the app sends ("Destroyed as per Court
Order" -> Destroyed); settings already saved keep their values."""
import copy

from django.db import migrations, models

import apps.muddemal.models

NEW = {
    'source_modules': 'Which source module a case belongs to: module keys and words',
    'category_icons': 'Icon of each property type on the Analytics page',
    'screen_text': 'Screen text to show in place of the app\'s own',
}


def save_settings(apps, schema_editor):
    from apps.muddemal.services.settings_service import DEFAULTS, DISPOSAL_ROLES
    Config = apps.get_model('muddemal', 'MuddemalConfig')
    for key, description in NEW.items():
        Config.objects.get_or_create(config_key=key, defaults={
            'config_value': copy.deepcopy(DEFAULTS[key]), 'description': description})
    rules = Config.objects.filter(config_key='status_rules').first()
    if rules and isinstance(rules.config_value, dict):
        value = dict(rules.config_value)
        value['on_disposal'] = {**DISPOSAL_ROLES, **(value.get('on_disposal') or {})}
        rules.config_value = value
        rules.save(update_fields=['config_value'])


def remove_settings(apps, schema_editor):
    apps.get_model('muddemal', 'MuddemalConfig').objects.filter(config_key__in=list(NEW)).delete()


class Migration(migrations.Migration):
    dependencies = [('muddemal', '0014_rule_settings')]
    operations = [
        migrations.AlterField(
            model_name='muddemalproperty', name='property_status',
            field=models.CharField(db_index=True, default=apps.muddemal.models.default_property_status, max_length=64)),
        migrations.AlterField(
            model_name='muddemalfslrecord', name='report_received_status',
            field=models.CharField(db_index=True, default='Pending', max_length=32)),
        migrations.AlterField(
            model_name='muddemaldisposal', name='disposal_type',
            field=models.CharField(max_length=64)),
        migrations.RunPython(save_settings, remove_settings),
    ]
