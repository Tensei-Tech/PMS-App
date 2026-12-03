"""
Who may see, edit and delete which case records, by the admin hierarchy:

- master admin, state admin: every station of their state tenant;
- district admin, city admin: the police stations of their district / city;
- division admin: the police stations of their sub-division;
- station head and officers: their own station and additional_stations.

Station names are compared case-insensitively.
"""
from django.db.models import Q

from apps.core.permissions import check_dynamic_permission


def _level(user):
    from apps.authentication.approval_scope import MASTER, STATE, caller_level
    if getattr(user, 'role_id', '') == 'master_admin' or getattr(user, 'user_type', '') == 'master':
        return MASTER
    level = caller_level(user)
    # A role granted state-wide viewing sees the whole state.
    if level < STATE and check_dynamic_permission(user, 'state:view_all'):
        level = STATE
    return level


def sees_all_stations(user):
    if not user or not getattr(user, 'is_authenticated', False):
        return False
    from apps.authentication.approval_scope import STATE
    return _level(user) >= STATE


def _own_stations(user):
    names = [getattr(user, 'station_name', '')] + list(getattr(user, 'additional_stations', None) or [])
    return [n.strip() for n in names if isinstance(n, str) and n.strip()]


def district_stations(district, district_id=''):
    """The police stations of a district (or city): from the station list,
    plus the stations of officers posted there (cities have no list yet)."""
    from apps.stations.models import PoliceStation
    from apps.users.models import OfficerProfile
    district, district_id = (district or '').strip(), (district_id or '').strip()
    if not (district or district_id):
        return []
    station_q, officer_q = Q(pk__in=[]), Q(pk__in=[])
    if district:
        # The station's own district / city name wins; its district link
        # counts only when that name is blank (a city station keeps the
        # surrounding district's link but is named for the city).
        unnamed = Q(district_name__isnull=True) | Q(district_name='')
        station_q |= Q(district_name__iexact=district) | (unnamed & Q(district__name__iexact=district))
        officer_q |= Q(district__iexact=district)
    if district_id:
        station_q |= Q(district_id=district_id)
        officer_q |= Q(district_id=district_id)
    names = list(PoliceStation.objects.filter(station_q).values_list('station_name', flat=True))
    names += list(OfficerProfile.objects.filter(officer_q).values_list('station_name', flat=True))
    seen, out = set(), []
    for n in names:
        n = (n or '').strip()
        if n and n.casefold() not in seen:
            seen.add(n.casefold())
            out.append(n)
    return out


def allowed_stations(user):
    """None when the user may see every station, else the list of station names they may see."""
    from apps.authentication.approval_scope import DISTRICT, STATE
    if not user or not getattr(user, 'is_authenticated', False):
        return []
    level = _level(user)
    if level >= STATE:
        return None
    if level == DISTRICT:
        return district_stations(getattr(user, 'district', '') or getattr(user, 'district_name', ''),
                                 getattr(user, 'district_id', ''))
    # Division admin: their own station plus the division's stations
    # (kept in additional_stations); station head and officers: their own.
    return _own_stations(user)


def scope_by_station(queryset, user, field='station_name'):
    """Restrict a queryset to the stations the user may see."""
    stations = allowed_stations(user)
    if stations is None:
        return queryset
    if not stations:
        return queryset.none()
    q = Q()
    for name in stations:
        q |= Q(**{f'{field}__iexact': name})
    return queryset.filter(q)


_ALL_STATIONS = {'all', 'all stations'}


def filter_by_station_param(queryset, station_param, field='station_name'):
    """Narrow a case queryset by the ?station_name= the app sends. The app sends
    the officer's station, or - for an officer with no station (state / district
    level) - their district or 'ALL':
      a station (a police station, or a station name cases use) -> that station;
      a district -> the district's stations;
      'ALL' or anything else -> no narrowing (the officer's own scope applies).
    Run inside the tenant context."""
    from apps.cases.models import CaseRecord
    from apps.stations.models import PoliceStation
    name = str(station_param or '').strip()
    if not name or name.lower() in _ALL_STATIONS:
        return queryset
    if (PoliceStation.objects.filter(station_name__iexact=name).exists()
            or CaseRecord.objects.filter(station_name__iexact=name).exists()):
        return queryset.filter(**{f'{field}__iexact': name})
    district_stations = list(PoliceStation.objects.filter(
        Q(district_name__iexact=name) | Q(district__name__iexact=name)
    ).values_list('station_name', flat=True))
    if district_stations:
        return queryset.filter(**{f'{field}__in': district_stations})
    return queryset


def can_access_station(user, station_name):
    stations = allowed_stations(user)
    if stations is None:
        return True
    return bool(station_name) and station_name.strip().lower() in {s.lower() for s in stations}


# Station heads and above supervise every case they can see; these
# permissions give the same right to a role without a station-level role id.
STATION_WIDE_EDIT_PERMISSIONS = ('case:edit_station', 'station:case:edit', 'case:edit_district')


def _uid(user):
    return str(getattr(user, 'uid', '') or getattr(user, 'id', '') or '')


def is_case_creator(user, case):
    uid = _uid(user)
    return bool(uid) and str(case.created_by or '') == uid


def _is_master(user):
    return getattr(user, 'role_id', '') == 'master_admin' or getattr(user, 'user_type', '') == 'master'


def can_edit_case(user, case):
    """
    Officers edit only their own cases: ones they created or are the IO of.
    Station heads and above edit any case of the stations they can see.
    """
    if not can_access_station(user, case.station_name):
        return False
    from apps.authentication.approval_scope import STATION, role_level
    if _is_master(user) or role_level(getattr(user, 'role_id', '')) >= STATION:
        return True
    if any(check_dynamic_permission(user, p) for p in STATION_WIDE_EDIT_PERMISSIONS):
        return True
    uid = _uid(user)
    return is_case_creator(user, case) or (bool(uid) and str(case.assigned_officer_uid or '') == uid)


def can_delete_case(user, case):
    """Only the officer who created a case may delete it (and a master admin)."""
    if not can_access_station(user, case.station_name):
        return False
    return _is_master(user) or is_case_creator(user, case)
