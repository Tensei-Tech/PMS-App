"""
A Type of Property can borrow a case form's property list: its
applicable_property_rules {"form_list": "<list key>"} names a repeating group
of the case forms (e.g. the Theft form's 'theft_stolen_props'). The Muddemal
property form then shows that list's type picker and fields, so both forms
are set up in one place (crimetab FieldTemplateField).
"""
from typing import Any, Dict, List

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
