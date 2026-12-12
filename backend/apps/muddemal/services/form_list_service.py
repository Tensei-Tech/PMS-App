"""
A Type of Property can borrow a case form's property list: its
applicable_property_rules {"form_list": "<list key>"} names a repeating group
of the case forms (e.g. the Theft form's 'theft_stolen_props'). The Muddemal
property form then shows that list's type picker and fields, so both forms
are set up in one place (crimetab FieldTemplateField).
"""
from apps.muddemal.services.settings_service import DEFAULTS, get_setting, status
from typing import Any, Dict, List, Optional

from apps.crimetab.models import FieldTemplateField


def _field_json(f: FieldTemplateField) -> Dict[str, Any]:
    """The shape the case forms send (crimetab dynamic_form_service)."""
    config = f.field_config if isinstance(f.field_config, dict) else {}
    return {
        'field_def_id': f.field_def_id,
        'field_label': f.field_label,
        'field_key': f.field_key,
        'field_source': f.field_source,
        'field_type': f.field_type,
        'is_required': f.is_required,
        'section': getattr(f, 'section', None),
        'display_order': f.display_order,
        'depends_on_field_key': f.depends_on_field_key,
        'depends_on_value': f.depends_on_value,
        'options_source': f.options_source or None,
        'parent_field_key': f.parent_field_key,
        'field_config': config,
        'is_auto_generated': False,
        'is_readonly': config.get('read_only') is True,
        'default_value': None,
    }


def form_list_fields(list_key: str) -> List[Dict[str, Any]]:
    """The list itself, then its fields in order; [] if no such list."""
    if not list_key:
        return []
    group = FieldTemplateField.objects.filter(field_key=list_key, field_type='repeating_group').first()
    if group is None:
        return []
    children = FieldTemplateField.objects.filter(
        template_id=group.template_id, parent_field_key=list_key,
    ).order_by('display_order', 'field_def_id')
    return [_field_json(group), *(_field_json(c) for c in children)]


_YES = {'true', 'yes', 'y', '1', 'on'}


def _ticked(value: Any) -> bool:
    return value is True or str(value or '').strip().lower() in _YES


def status_from_form_lists(extra_fields: Any) -> Optional[str]:
    """The property status the case form lists in [extra_fields] say, or None
    when there is no such list. Per item: Recovered ticked and Returned to
    Owner ticked -> returned; Recovered with extent Total (or none given) ->
    recovered; Recovered with a part extent -> partly; else not recovered.
    All the items together:
      every item returned       -> 'Returned to Owner'
      none recovered            -> 'Stolen – Not Recovered'
      every item recovered      -> 'Recovered'
      anything in between       -> 'Partially Recovered'
    The fields come from the list's own settings: the group's recovered_field
    and the fields marked 'extent' or 'return' (crimetab FieldTemplateField).
    The statuses and the full extent values: setting status_rules.recovery.
    """
    recovery = {**DEFAULTS['status_rules']['recovery'], **(get_setting('status_rules').get('recovery') or {})}
    full_values = [str(v) for v in recovery.get('full_extent_values') or []]
    if not isinstance(extra_fields, dict):
        return None
    lists = {
        g.field_key: g.field_config
        for g in FieldTemplateField.objects.filter(
            field_type='repeating_group', field_key__in=[k for k, v in extra_fields.items() if isinstance(v, list)])
        if isinstance(g.field_config, dict) and g.field_config.get('recovered_field')
    }
    if not lists:
        return None
    states = []
    for list_key, config in lists.items():
        children = list(FieldTemplateField.objects.filter(parent_field_key=list_key))
        extent_keys = [c.field_key for c in children if (c.field_config or {}).get('extent')]
        return_keys = [c.field_key for c in children
                       if (c.field_config or {}).get('return') and c.field_type == 'checkbox']
        for row in extra_fields[list_key]:
            if not isinstance(row, dict):
                continue
            if not _ticked(row.get(config['recovered_field'])):
                states.append('none')
            elif any(_ticked(row.get(k)) for k in return_keys):
                states.append('returned')
            elif all(str(row.get(k) or '').strip() in full_values for k in extent_keys):
                states.append('full')
            else:
                states.append('partly')
    if not states:
        return None
    if all(s == 'returned' for s in states):
        return status(recovery['returned'])
    if all(s == 'none' for s in states):
        return status(recovery['none'])
    if all(s in ('full', 'returned') for s in states):
        return status(recovery['recovered'])
    return status(recovery['partly'])
