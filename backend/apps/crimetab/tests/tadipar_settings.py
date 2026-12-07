"""Test helper: the settings rows that migrations 0260 / 0261 seed in a real database
(the test database is built from the models, without data migrations)."""
import importlib
import json

from apps.crimetab.models.dynamic_engine import ModuleSetting
from apps.crimetab.services import module_config


def _put(module_key, setting_key, value):
    ModuleSetting.objects.update_or_create(
        module_key=module_key, setting_key=setting_key,
        defaults={'setting_value': json.dumps(value, ensure_ascii=False)})


def seed_tadipar_settings():
    """Tadipar mapping, the non-crime and no-accused module lists, the Preventive mapping."""
    tadipar = importlib.import_module('apps.crimetab.migrations.0260_tadipar_settings_to_database')
    for module_key, setting_key, value in tadipar.ROWS:
        _put(module_key, setting_key, value)
    preventive = importlib.import_module('apps.crimetab.migrations.0261_preventive_texts_and_mapping_to_database')
    _put('preventive', 'table_mapping', preventive.TABLE_MAPPING)
    _put('cases', 'no_accused_modules', preventive.NO_ACCUSED)
    module_config.clear_cache()


seed_service_settings = seed_tadipar_settings
