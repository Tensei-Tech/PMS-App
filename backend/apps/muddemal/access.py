"""
Who may see, edit and delete Muddemal registers and properties: the same
rules as case records (apps/crimetab/case_access.py).

- See: the stations the user may see, by the admin hierarchy (an officer
  their own station(s), a division / district / state admin their area).
  The app narrows PC to ASI further to their own cases, as on the case pages.
- Edit (the property, its movements, FSL and disposal): only the officer who
  added the property; for a property copied in from a case, the officer who
  created that case. Whatever their rank.
- Delete: the same officer, and only for a property added by hand. A property
  copied in from a case comes back with the next save of the case, so it is
  removed by changing the case.
"""
from types import SimpleNamespace

from django.db.models import Q

from apps.crimetab.case_access import allowed_stations as _allowed_stations, is_case_creator, scope_by_station

AUTO_SYNC = 'auto_sync'


def allowed_stations(user):
    """case_access.allowed_stations, worked out once per request: a property
    list asks it for every property."""
    cached = getattr(user, '_muddemal_stations', AUTO_SYNC)
    if cached == AUTO_SYNC:
        cached = _allowed_stations(user)
        try:
            user._muddemal_stations = cached
        except AttributeError:
            pass
    return cached


def can_access_station(user, station_name):
    stations = allowed_stations(user)
    if stations is None:
        return True
    return bool(station_name) and station_name.strip().lower() in {s.lower() for s in stations}


def scope_registers(queryset, user):
    return scope_by_station(queryset, user, field='station_name')


def scope_properties(queryset, user):
    return scope_by_station(queryset, user, field='muddemal_record__station_name')


def _station(prop):
    reg = prop.muddemal_record
    return reg.station_name if reg else ''


def is_from_case(prop):
    """Copied in from a case (auto-fetch or 'link'), not added by hand."""
    if prop.created_by == AUTO_SYNC:
        return True
    return bool(prop.source_record_id) and (prop.source_module or 'manual') != 'manual'


def owner_uid(prop):
    """Who owns the property: the officer who added it, or for one the
    auto-fetch added, the officer who created its case."""
    if prop.created_by and prop.created_by != AUTO_SYNC:
        return prop.created_by
    reg = prop.muddemal_record
    case = reg.cr_case if reg else None
    return (case.created_by if case else '') or ''


def can_view_property(user, prop):
    return can_access_station(user, _station(prop))


def can_edit_property(user, prop):
    return can_view_property(user, prop) and is_case_creator(user, SimpleNamespace(created_by=owner_uid(prop)))


def can_delete_property(user, prop):
    return can_edit_property(user, prop) and not is_from_case(prop)


def can_edit_register(user, register):
    """A register (its header) is changed or deleted only by the officer who
    created it; one the auto-fetch made belongs to its case's creator."""
    owner = register.created_by
    if not owner or owner == AUTO_SYNC:
        owner = register.cr_case.created_by if register.cr_case else ''
    return can_access_station(user, register.station_name) and is_case_creator(
        user, SimpleNamespace(created_by=owner))


_ALL = {'', 'ALL', 'ALL STATIONS', 'ALL_STATIONS', 'ALL POLICE STATIONS'}


def dashboard_station(user, requested):
    """The station(s) a report may cover: the one asked for, if the user may
    see it; for 'all', every station the user may see (a list when they are
    limited to some). None means every station (state level); False means
    not allowed."""
    stations = allowed_stations(user)
    name = (requested or '').strip()
    if name.upper() not in _ALL:
        return name if can_access_station(user, name) else False
    if stations is None:
        return None
    if not stations:
        return False
    return stations[0] if len(stations) == 1 else list(stations)


def filter_station(queryset, station, field='station_name'):
    """Narrow [queryset] to [station]: a station name, or a list of them
    (from dashboard_station). None, blank or 'all' leaves it as it is."""
    if isinstance(station, (list, tuple)):
        q = Q(pk__in=[])
        for name in station:
            q |= Q(**{f'{field}__iexact': name})
        return queryset.filter(q)
    if station and station.strip().upper() not in _ALL:
        return queryset.filter(**{field: station})
    return queryset
