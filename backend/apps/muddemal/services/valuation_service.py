from decimal import Decimal, ROUND_HALF_UP
from typing import Dict, Any, Iterable, Optional
from django.db.models import QuerySet, Sum, Q
from apps.muddemal.services.settings_service import get_setting, status, status_group
from apps.muddemal.models import MuddemalProperty, MuddemalRegister


def compute_item_value(
    quantity: Any,
    unit_value: Any,
    manual_total: Optional[Any] = None
) -> Decimal:
    """
    Computes total item value safely using Decimal arithmetic.
    If manual_total is provided and > 0, it takes precedence.
    Otherwise Quantity x Unit Value is calculated.
    """
    try:
        if manual_total is not None and Decimal(str(manual_total)) > 0:
            return Decimal(str(manual_total)).quantize(Decimal('0.01'), rounding=ROUND_HALF_UP)
    except Exception:
        pass

    try:
        qty = Decimal(str(quantity or 1))
        u_val = Decimal(str(unit_value or 0))
        return (qty * u_val).quantize(Decimal('0.01'), rounding=ROUND_HALF_UP)
    except Exception:
        return Decimal('0.00')


def calculate_register_valuations(register: MuddemalRegister) -> Dict[str, Any]:
    """
    Computes comprehensive, mathematically rigorous valuation metrics for a Muddemal Register.
    Stolen property metrics are strictly segregated from general seized properties to prevent double counting.
    """
    properties = MuddemalProperty.objects.filter(muddemal_record=register)
    return calculate_property_set_valuations(properties)


# Stolen items partition: the category or the status is one of these
# (settings: category_inference.stolen_value_categories, status group 'stolen')
def _stolen_categories():
    return get_setting('category_inference').get('stolen_value_categories') or []


def _stolen_statuses():
    return status_group('stolen')


def stolen_property_q() -> Q:
    return Q(property_category__category_code__in=_stolen_categories()) | Q(property_status__in=_stolen_statuses())


def recovered_amount(p: MuddemalProperty) -> Decimal:
    """
    Recovered value of one stolen item.
    """
    val = p.total_item_value or Decimal('0.00')
    if p.property_status in status_group('recovered_value'):
        return val
    if p.property_status != status('partly_recovered'):
        return Decimal('0.00')
    # Check extra_fields for specific recovered portion, else default to val
    extra = p.extra_fields if isinstance(p.extra_fields, dict) else {}
    part_val = extra.get('recovered_value') or extra.get('partial_recovered_amount')
    if part_val is None:
        return val
    try:
        return Decimal(str(part_val))
    except Exception:
        return val


def calculate_property_set_valuations(properties: Iterable[MuddemalProperty]) -> Dict[str, Any]:
    """
    Computes aggregated valuation metrics across any filtered set of Muddemal properties
    (a queryset, or properties already loaded), reading them at most once.
    """
    if isinstance(properties, QuerySet) and properties._result_cache is None:
        properties = properties.select_related('property_category')
    properties = list(properties)
    stolen_categories, stolen_statuses = _stolen_categories(), _stolen_statuses()
    partly, released = status('partly_recovered'), status_group('released_value')
    stolen = [
        p for p in properties
        if p.property_category.category_code in stolen_categories or p.property_status in stolen_statuses
    ]

    total_stolen_items_count = len(stolen)

    total_stolen_value = Decimal('0.00')
    recovered_value = Decimal('0.00')
    partially_recovered_value = Decimal('0.00')
    returned_to_owner_value = Decimal('0.00')

    for p in stolen:
        val = p.total_item_value or Decimal('0.00')
        total_stolen_value += val

        recovered = recovered_amount(p)
        recovered_value += recovered
        if p.property_status == partly:
            partially_recovered_value += recovered
        elif p.property_status in released:
            returned_to_owner_value += recovered

    not_recovered_value = max(Decimal('0.00'), total_stolen_value - recovered_value)
    property_pending_recovery_value = not_recovered_value

    if total_stolen_value > 0:
        rec_pct_dec = (recovered_value / total_stolen_value) * Decimal('100.00')
        recovery_percentage_num = float(rec_pct_dec.quantize(Decimal('0.01'), rounding=ROUND_HALF_UP))
        recovery_percentage_str = f"{recovery_percentage_num:.2f}%"
    else:
        recovery_percentage_num = 0.0
        recovery_percentage_str = "N/A"

    # Seized properties partition: items seized during raids/investigations
    # (Excludes purely stolen items that are not yet seized/recovered)
    seized_statuses = status_group('seized_value')
    seized_categories = get_setting('category_inference').get('seized_value_categories') or []
    not_recovered = status('stolen')

    total_seized_value = Decimal('0.00')
    for p in properties:
        if p.property_status == not_recovered:
            continue
        if p.property_status in seized_statuses or p.property_category.category_code in seized_categories:
            total_seized_value += (p.total_item_value or Decimal('0.00'))

    # All items total registered value
    total_registered_value = sum((p.total_item_value or Decimal('0.00')) for p in properties)

    return {
        'total_items_count': len(properties),
        'total_stolen_items_count': total_stolen_items_count,
        'total_stolen_value': float(total_stolen_value),
        'recovered_property_value': float(recovered_value),
        'not_recovered_property_value': float(not_recovered_value),
        'partially_recovered_property_value': float(partially_recovered_value),
        'returned_property_value': float(returned_to_owner_value),
        'property_pending_recovery_value': float(property_pending_recovery_value),
        'total_seized_property_value': float(total_seized_value),
        'total_registered_value': float(total_registered_value),
        'recovery_percentage': recovery_percentage_str,
        'recovery_percentage_numeric': recovery_percentage_num,
        'has_stolen_property': total_stolen_items_count > 0,
    }
