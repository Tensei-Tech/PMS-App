"""
The police "Stolen and Recovered Property" statement: property offences by crime
head for the month and the same month last year, then both years up to that month.
"""
from collections import defaultdict
from datetime import date
from decimal import Decimal, InvalidOperation
from typing import Any, Dict, List, Optional

from django.db.models import Q, QuerySet
from django.db.models.functions import Coalesce
from django.utils import timezone
from django.utils.dateparse import parse_date

from apps.authentication.approval_scope import DISTRICT, DIVISION, caller_level
from apps.cases.comparative_service import is_case_detected
from apps.cases.utils import crime_case_q, named_accused_case_ids
from apps.crimetab.case_access import allowed_stations, district_stations
from apps.crimetab.models import CaseExtraFieldValue, FieldTemplateField
from apps.muddemal.models import MuddemalProperty
from apps.muddemal.services.valuation_service import recovered_amount, stolen_property_q
from apps.stations.models import PoliceStation

# Statement rows: (Sr. No., particular, heads counted in it, kind of row)
ROWS = [
    ('1', 'Dacoity', ['dacoity'], 'head'),
    ('2', 'Robbery', ['robbery'], 'head'),
    ('3', 'Total H.B.T.', ['hbt_day', 'hbt_night'], 'subtotal'),
    ('', 'H.B.T. Day', ['hbt_day'], 'sub'),
    ('', 'H.B.T. Night', ['hbt_night'], 'sub'),
    ('4', 'Total Theft', ['vehicle_theft', 'other_theft'], 'subtotal'),
    ('', 'M.Vehicle Theft', ['vehicle_theft'], 'sub'),
    ('', 'Other Theft', ['other_theft'], 'sub'),
    ('', 'Total', ['dacoity', 'robbery', 'hbt_day', 'hbt_night', 'vehicle_theft', 'other_theft'], 'total'),
]

# Words in a case's tab name -> head, first match wins
HEAD_WORDS = [
    ('dacoity', 'dacoity'),
    ('robbery', 'robbery'),
    ('robery', 'robbery'),
    ('hbt', 'hbt'),
    ('house break', 'hbt'),
    ('wheeler', 'vehicle_theft'),
    ('vehicle theft', 'vehicle_theft'),
    ('theft', 'other_theft'),
    ('snatch', 'other_theft'),
]

# Chain Snatching's list has no field_config marking its value field
SNATCH_LIST, SNATCH_VALUE = 'snatch_stolen_props', 'snatch_stolen_value'


def _head_of(case) -> Optional[str]:
    names = [link.category.category_name for link in case.category_links.all() if link.category]
    for name in [*names, case.sub_category, case.module_key]:
        name = (name or '').lower()
        for word, head in HEAD_WORDS:
            if word in name:
                return head
    return None


def _hbt_head(case) -> str:
    """Day is 6 am to 6 pm, by the time of occurrence."""
    spot = getattr(case, 'spot', None)
    when = (spot and spot.occurrence_datetime) or case.incident_date
    if when and 6 <= timezone.localtime(when).hour < 18:
        return 'hbt_day'
    return 'hbt_night'


def _amount(value) -> Decimal:
    try:
        return Decimal(str(value or '0').replace(',', '').replace('₹', '').strip() or '0')
    except InvalidOperation:
        return Decimal('0')


def _date(value) -> Optional[date]:
    """A recovery date as the forms send it: dd/mm/yyyy or ISO."""
    text = str(value or '').strip()[:10]
    if '/' in text:
        text = '-'.join(reversed(text.split('/')))
    try:
        return parse_date(text)
    except ValueError:
        return None


def _shown(field, list_config, row_type) -> bool:
    """Whether the form shows (and so counts) this value field for the item's type."""
    row_type = (row_type or list_config.get('untyped_as') or '').strip().lower()
    show_for = (field.field_config or {}).get('show_for_types')
    if isinstance(show_for, list):
        return row_type in [str(s).strip().lower() for s in show_for]
    if field.depends_on_field_key and field.depends_on_field_key == list_config.get('type_field'):
        return row_type in [s.strip().lower() for s in (field.depends_on_value or '').split('|')]
    return True


class _Property:
    """One case's stolen value and its recoveries [(date or None, amount)]."""

    def __init__(self):
        self.stolen = Decimal('0')
        self.recoveries = []

    @property
    def recovered(self):
        return sum((a for _, a in self.recoveries), Decimal('0'))


def _form_property(case_ids):
    """The stolen property lists of the Theft / Robbery / Dacoity / HBT forms:
    ({case id: _Property}, {ids of cases with a stolen vehicle})."""
    lists = {
        f.field_key: f.field_config or {}
        for f in FieldTemplateField.objects.filter(field_type='repeating_group')
        if (f.field_config or {}).get('recovered_field') or f.field_key == SNATCH_LIST
    }
    fields = {f.field_def_id: f for f in FieldTemplateField.objects.filter(parent_field_key__in=list(lists))}

    rows = defaultdict(dict)  # (case, list, row) -> {field: value}
    for case_id, field_id, row_no, value in CaseExtraFieldValue.objects.filter(
        case_id__in=case_ids, field_def_id__in=list(fields)
    ).values_list('case_id', 'field_def_id', 'row_no', 'field_value'):
        field = fields[field_id]
        rows[(case_id, field.parent_field_key, row_no)][field] = value

    out, vehicle_cases = defaultdict(_Property), set()
    for (case_id, list_key, _row), values in rows.items():
        config = lists[list_key]
        by_key = {f.field_key: v for f, v in values.items()}
        row_type = by_key.get(config.get('type_field')) or ''
        if 'vehicle' in row_type.lower():
            vehicle_cases.add(case_id)

        value, recovered_value, extent, recovered_on = Decimal('0'), Decimal('0'), '', None
        for field, text in values.items():
            cfg = field.field_config or {}
            if cfg.get('recovery_value'):
                recovered_value += _amount(text)
            elif cfg.get('extent'):
                extent = text or ''
            elif cfg.get('part') == 'recovery' and field.field_type in ('date', 'datetime'):
                recovered_on = _date(text)
            elif (cfg.get('sum_value') or field.field_key == SNATCH_VALUE) and _shown(field, config, row_type):
                value += _amount(text)

        out[case_id].stolen += value
        ticked = str(by_key.get(config.get('recovered_field')) or '').strip().lower() in ('yes', 'true', '1')
        if ticked:
            # No amount written: a Total recovery is the stolen value (as the form counts it)
            amount = recovered_value or (value if extent.strip() == 'Total' else Decimal('0'))
            out[case_id].recoveries.append((recovered_on, amount))
    return out, vehicle_cases


def _muddemal_property(case_ids):
    """{case id: _Property} from the Muddemal register."""
    out = defaultdict(_Property)
    for p in MuddemalProperty.objects.filter(
        stolen_property_q(), muddemal_record__cr_case_id__in=case_ids
    ).select_related('muddemal_record'):
        prop = out[p.muddemal_record.cr_case_id]
        prop.stolen += p.total_item_value or Decimal('0')
        prop.recoveries.append((p.recovery_date, recovered_amount(p)))
    return out


def _station_title(name: str) -> str:
    """'Tiroda Police Station' -> 'P.S. TIRODA'"""
    short = name.upper().removesuffix('POLICE STATION').strip()
    return f'P.S. {short}' if short and short != name.upper() else name.upper()


def get_statement_unit(cases: QuerySet, user, district: str = '', station: str = ''):
    """
    Narrow `cases` (already limited to what the user may see) to one sheet of the
    statement: a police station, a whole district, or everything the user sees.
    Returns the cases and {unit: heading, districts, stations: what can be picked}.
    """
    own = allowed_stations(user)  # None: every station
    districts = []
    if own is None:
        districts = sorted({d for d in PoliceStation.objects.values_list('district_name', flat=True) if d})
        # Without a district only the stations that have cases: the state has hundreds
        stations = district_stations(district) if district else cases.order_by().values_list(
            'station_name', flat=True).distinct()
    else:
        district = ''
        stations = own
    stations = sorted({s for s in stations if s})

    if station:
        cases = cases.filter(station_name__iexact=station)
        unit = _station_title(station)
    elif district:
        in_district = Q(pk__in=[])
        for name in stations:
            in_district |= Q(station_name__iexact=name)
        cases = cases.filter(in_district)
        unit = f'{district.upper()} DIST.'
    elif len(stations) == 1:
        unit = _station_title(stations[0])
    elif own is not None and caller_level(user) == DISTRICT:
        unit = f"{(getattr(user, 'district', '') or '').upper()} DIST.".strip()
    elif own is not None and caller_level(user) == DIVISION and getattr(user, 'division_name', ''):
        unit = f'{user.division_name.upper()} DIVISION'
    else:
        unit = 'ALL STATIONS'
    return cases, {'unit': unit, 'districts': districts, 'stations': stations}


def _percent(part, whole) -> int:
    return round(part * 100 / whole) if whole else 0


def get_stolen_recovered_statement(cases: QuerySet, year: int, month: int) -> Dict[str, Any]:
    """
    `cases` is the case queryset the user may see. Reg. / Det. / Stolen count in the
    period of the case; a recovery counts in the period it was made (its recovery date,
    else the case's), so Recovered can be more than Stolen.
    """
    month_end = date(year + month // 12, month % 12 + 1, 1)  # first day after the month
    month_end_py = month_end.replace(year=month_end.year - 1)
    name = date(year, month, 1).strftime('%b')  # 'Nov'
    periods = [
        (f'{name} {year}', date(year, month, 1), month_end),
        (f'{name} {year - 1}', date(year - 1, month, 1), month_end_py),
        (f'Upto {name} {year}', date(year, 1, 1), month_end),
        (f'Upto {name} {year - 1}', date(year - 1, 1, 1), month_end_py),
    ]

    words = Q()
    for word, _head in HEAD_WORDS:
        words |= (Q(sub_category__icontains=word) | Q(module_key__icontains=word)
                  | Q(category_links__category__category_name__icontains=word))
    candidates = (
        cases.filter(words).filter(crime_case_q()).exclude(module_key__in=['ad', 'preventive'])
        .annotate(record_date=Coalesce('incident_date', 'created_at'))
        .select_related('spot').prefetch_related('category_links__category')
        .defer('extra_fields', 'description').distinct()
    )
    by_id = {c.pk: c for c in candidates}
    ids = list(by_id)
    named_ids = {str(r['case_id']) for r in named_accused_case_ids().filter(case_id__in=ids)}
    form, vehicle_cases = _form_property(ids)
    register = _muddemal_property(ids)

    def empty():
        return {'registered_case_ids': [], 'detected_case_ids': [], 'stolen': Decimal('0'), 'recovered': Decimal('0')}

    cells = [defaultdict(empty) for _ in periods]
    for case_id, case in by_id.items():
        head = _head_of(case)
        if head is None:
            continue
        if head == 'hbt':
            head = _hbt_head(case)
        elif head == 'other_theft' and case_id in vehicle_cases:
            head = 'vehicle_theft'

        # The same item can be in the case form and in the register, so the two are
        # not added up: the one with the higher value counts
        sources = [s[case_id] for s in (form, register) if case_id in s] or [_Property()]
        stolen = max(s.stolen for s in sources)
        recoveries = max(sources, key=lambda s: s.recovered).recoveries
        case_date = timezone.localtime(case.record_date).date()
        detected = is_case_detected(case, named_ids)

        for (_label, start, end), cell in zip(periods, cells):
            if start <= case_date < end:
                data = cell[head]
                data['registered_case_ids'].append(str(case_id))
                if detected:
                    data['detected_case_ids'].append(str(case_id))
                data['stolen'] += stolen
            for recovered_on, amount in recoveries:
                if start <= (recovered_on or case_date) < end:
                    cell[head]['recovered'] += amount

    def total(cell, heads: List[str]) -> Dict[str, Any]:
        parts = [cell[h] for h in heads if h in cell]
        reg = [i for p in parts for i in p['registered_case_ids']]
        det = [i for p in parts for i in p['detected_case_ids']]
        stolen = sum((p['stolen'] for p in parts), Decimal('0'))
        recovered = sum((p['recovered'] for p in parts), Decimal('0'))
        return {
            'registered': len(reg),
            'detected': len(det),
            'detected_percent': _percent(len(det), len(reg)),
            'stolen': float(stolen),
            'recovered': float(recovered),
            'recovered_percent': _percent(recovered, stolen),
            'registered_case_ids': reg,
            'detected_case_ids': det,
        }

    return {
        'year': year,
        'month': month,
        'periods': [label for label, _start, _end in periods],
        'rows': [
            {'sr_no': sr, 'particular': name, 'kind': kind, 'values': [total(cell, heads) for cell in cells]}
            for sr, name, heads, kind in ROWS
        ],
    }
