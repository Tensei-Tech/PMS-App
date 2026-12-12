"""
JSON settings kept in the module_settings table (ModuleSetting), read with a short
cache so a row edited in the database applies within CACHE_SECONDS.

Used for answers the code must not hold: which case modules a tab covers, how a
tab's form keys map to its table columns, which modules are not crimes.
"""
import json
import time

CACHE_SECONDS = 60
_cache = {}


def _schema():
    from apps.core.tenancy import _get_schema_stack
    stack = _get_schema_stack()
    return stack[-1] if stack else 'public'


def get_json_setting(module_key, setting_key, default=None):
    """The setting's value parsed from JSON; `default` when the row is missing or not JSON."""
    key = (_schema(), module_key, setting_key)
    hit = _cache.get(key)
    now = time.monotonic()
    if hit is not None and now - hit[0] < CACHE_SECONDS:
        return hit[1]
    from apps.crimetab.models.dynamic_engine import ModuleSetting
    row = ModuleSetting.objects.filter(module_key=module_key, setting_key=setting_key).first()
    value = default
    if row is not None and row.setting_value:
        try:
            value = json.loads(row.setting_value)
        except ValueError:
            value = default
    _cache[key] = (now, value)
    return value


def clear_cache():
    _cache.clear()
