"""
Preventive reminders to the Investigating Officer (IO), laid out like the NAFIS reminders.

A pending Preventive case (no Preventive No. + Date yet) reminds its IO at the milestone days
and every day after the last one; the IO can also be reminded by hand from the list. All
days and texts are module_settings preventive / reminder_config (a JSON object), so
nothing about the schedule or the wording is held in code:

  milestone_days      [15, 20, 25, 30]   days after the case was registered
  daily_after_days    30                 a reminder every day after this many days
  category            category of the notification row
  title / message     {urgency} {crime_no} {station} {days} {officer}
  urgency_milestone / urgency_daily      the {urgency} words
  manual_*            the manual reminder's texts ({sender} {officer} {crime_no} {station})
"""
import datetime

from django.utils import timezone

from apps.cases.group_filters import preventive_case_q
from apps.cases.models import PREVENTIVE_DATE_KEYS, PREVENTIVE_NO_KEYS, CaseRecord
from apps.crimetab.service_tab_tables import preventive_modules
from apps.crimetab.services.module_config import get_json_setting


def reminder_config():
    config = get_json_setting('preventive', 'reminder_config', {})
    return config if isinstance(config, dict) else {}


def fill(template, values):
    try:
        return (template or '').format(**values)
    except (KeyError, IndexError, ValueError):
        return template or ''


def reminder_kind(days_passed, config=None):
    """'milestone' / 'daily' when a reminder is due on this day, else None."""
    config = config if config is not None else reminder_config()
    if days_passed in {int(d) for d in config.get('milestone_days') or []}:
        return 'milestone'
    daily_after = config.get('daily_after_days')
    if daily_after is not None and days_passed > int(daily_after):
        return 'daily'
    return None


def days_since_registered(case, today=None):
    today = today or timezone.now().date()
    registered = case.created_at.date() if case.created_at else today
    return (today - registered).days


def preventive_cases():
    """The cases the Preventive list shows: standalone Preventive cases and the crime cases
    that have a preventive action recorded (the same filter as the list)."""
    return CaseRecord.objects.filter(preventive_case_q()).distinct()


def _normal(key):
    return str(key).lower().replace(' ', '').replace('_', '').replace('-', '').replace('.', '')


def _first_text(data, keys):
    """The first filled answer among `keys`, looking inside nested objects too. Only a
    written answer counts: a whole section (an object or a list) under such a key is not
    an answer, so an empty Preventive No. inside the 'istegasha' section stays empty."""
    if not isinstance(data, dict):
        return ''
    wanted = {_normal(k) for k in keys}
    for key, value in data.items():
        if _normal(key) in wanted and value is not None and not isinstance(value, (dict, list)):
            text = str(value).strip()
            if text:
                return text
    for value in data.values():
        if isinstance(value, dict):
            found = _first_text(value, keys)
            if found:
                return found
    return ''


def status_config():
    config = get_json_setting('preventive', 'status_config', {})
    return config if isinstance(config, dict) else {}


def _lists_under(data, keys):
    """The lists stored under any of `keys`, searched at the top and inside nested objects."""
    found = []
    if isinstance(data, dict):
        for key, value in data.items():
            if key in keys and isinstance(value, list):
                found.append(value)
            elif isinstance(value, dict):
                found.extend(_lists_under(value, keys))
    return found


def _name_of(item, name_keys):
    if not isinstance(item, dict):
        return ''
    for key in name_keys:
        value = item.get(key)
        if value is not None and not isinstance(value, (dict, list)) and str(value).strip():
            return str(value).strip()
    return ''


def accused_progress(case, config=None):
    """How many of the case's accused have a preventive action: (applied, total).

    An accused has one when an action entry of the case names them (the Common Form's
    preventive actions), or, for the Preventive form whose single Preventive No. and Date
    cover the listed accused, when that number and date are both filled. A case with no named
    accused counts as one: done when an action entry exists or the number and date are filled.
    Which keys hold the lists and the names are status_config (a JSON object)."""
    config = config if config is not None else status_config()
    extra = case.extra_fields if isinstance(case.extra_fields, dict) else {}
    name_keys = config.get('name_keys') or []
    entry_fields = config.get('action_entry_fields') or []

    listed = {_name_of(i, name_keys).lower()
              for lst in _lists_under(extra, set(config.get('accused_list_keys') or [])) for i in lst}
    listed.discard('')
    entries = [i for lst in _lists_under(extra, set(config.get('action_list_keys') or [])) for i in lst
               if isinstance(i, dict) and any(str(i.get(f) or '').strip() for f in entry_fields)]
    acted = {_name_of(i, name_keys).lower() for i in entries}
    acted.discard('')
    number_and_date = bool(_first_text(extra, PREVENTIVE_NO_KEYS) and _first_text(extra, PREVENTIVE_DATE_KEYS))

    total_names = listed | acted
    if not total_names:
        return (1, 1) if (entries or number_and_date) else (0, 1)
    applied = set(acted)
    # The case's single Preventive No. + Date covers its listed accused only when the case
    # has no action entry of its own per accused (the Preventive form); otherwise only the
    # accused named in an entry have the action
    if number_and_date and not entries:
        applied |= listed
    return len(applied & total_names), len(total_names)


def preventive_status(case, config=None):
    """{'key': 'done' | 'in_progress' | 'pending', 'label', 'applied', 'total'}: all the accused have
    a preventive action = done, some = in progress, none = pending. The labels are status_config."""
    config = config if config is not None else status_config()
    applied, total = accused_progress(case, config)
    key = 'done' if total and applied >= total else ('in_progress' if applied else 'pending')
    label = (config.get('labels') or {}).get(key) or ''
    remaining = max(total - applied, 0)
    # the number of accused still without an action, shown on the status of the listed statuses
    badge = remaining if key in (config.get('badge_statuses') or []) and remaining else None
    return {'key': key, 'label': label, 'applied': applied, 'total': total,
            'remaining': remaining, 'badge': badge}


def preventive_done(case):
    """The preventive action is completed when every accused of the case has one."""
    return preventive_status(case)['key'] == 'done'


def pending_cases():
    """The Preventive list's cases whose Preventive No. and Date are not both filled yet."""
    return [c for c in preventive_cases() if not preventive_done(c)]


def io_name(case, config=None):
    """The IO of the case: the answer to the case's IO Name field (the keys are
    reminder_config io_name_keys, so an edit of the IO Name is followed), else the case's
    assigned officer."""
    config = config if config is not None else reminder_config()
    extra = case.extra_fields if isinstance(case.extra_fields, dict) else {}
    named = _first_text(extra, config.get('io_name_keys') or [])
    return named or (case.assigned_officer or '').strip()


def officer_targets(case, config=None):
    """[(officer id, station)] the IO's reminders go to: the officers named like the IO (those
    of the case's station first, else of any station), else the case's assigned officer id."""
    from apps.users.models import OfficerProfile
    name = io_name(case, config)
    if name:
        named = OfficerProfile.objects.filter(name__iexact=name)
        station = (case.station_name or '').strip()
        found = named.filter(station_name__iexact=station) if station else named.none()
        found = found if found.exists() else named
        targets = [(str(uid), st or '') for uid, st in found.values_list('uid', 'station_name')]
        if targets:
            return targets
    return [(str(case.assigned_officer_uid or ''), case.station_name or '')]


def officer_uids(case, config=None):
    return [uid for uid, _station in officer_targets(case, config)]


def values_for(case, days=None, sender='', config=None):
    config = config if config is not None else reminder_config()
    return {
        'crime_no': case.case_number or '',
        'station': case.station_name or '',
        'days': '' if days is None else str(days),
        'officer': io_name(case, config) or (config.get('default_officer_label') or ''),
        'sender': sender or '',
    }


def notify(case, uid, title, body, config=None, station=None):
    from apps.users.models import NotificationRecord
    config = config if config is not None else reminder_config()
    return NotificationRecord.objects.create(
        target_user_uid=uid,
        target_station_name=station if station is not None else case.station_name,
        title=title,
        body=body,
        category=config.get('category') or '',
        registration_uid=case.case_number,
        status='pending',
        is_read=False,
    )


def already_sent_today(case, uid, config):
    from apps.users.models import NotificationRecord
    today = timezone.now().date()
    return NotificationRecord.objects.filter(
        target_user_uid=uid, registration_uid=case.case_number,
        category=config.get('category') or '', created_at__date=today,
    ).exists()


def send_due_reminders(today=None):
    """Create today's scheduled reminders; returns how many were created."""
    config = reminder_config()
    today = today or timezone.now().date()
    sent = 0
    for case in pending_cases():
        days = days_since_registered(case, today)
        kind = reminder_kind(days, config)
        if not kind:
            continue
        values = values_for(case, days, config=config)
        urgency = fill(config.get('urgency_milestone' if kind == 'milestone' else 'urgency_daily'), values)
        title = fill(config.get('title'), {**values, 'urgency': urgency})
        body = fill(config.get('message'), values)
        for uid, station in officer_targets(case, config):
            if already_sent_today(case, uid, config):
                continue
            notify(case, uid, title, body, config, station)
            sent += 1
    return sent


# ── The Preventive list's extra tabs (My Cases / All Cases / Other Preventive) ────────────
# module_settings preventive / list_tabs: the tabs (key, label, rule) and, for the "involved"
# rule, which case columns and answers name the officer. The rules:
#   involved    the officer is on the case: its assigned officer or creator, or named in an
#               IO / registered-by answer
#   station     every Preventive case of the officer's police station
#   standalone  the cases added from the Preventive tab itself (a Preventive module case)

def list_tabs_config():
    config = get_json_setting('preventive', 'list_tabs', {})
    return config if isinstance(config, dict) else {}


def _answers_for(data, keys):
    """Every written answer under any of `keys`, at any depth (lower case)."""
    wanted = {_normal(k) for k in keys}
    found = set()
    if isinstance(data, dict):
        for key, value in data.items():
            if isinstance(value, (dict, list)):
                if isinstance(value, dict):
                    found |= _answers_for(value, keys)
            elif _normal(key) in wanted and value is not None and str(value).strip():
                found.add(str(value).strip().lower())
    return found


def is_involved(case, user, config=None):
    """Whether the officer is on the case (the columns and answer keys are list_tabs config)."""
    config = config if config is not None else list_tabs_config()
    rule = config.get('involved') or {}
    uid = str(getattr(user, 'uid', '') or getattr(user, 'pk', '') or '').strip()
    name = str(getattr(user, 'name', '') or '').strip().lower()
    if uid and any(str(getattr(case, col, '') or '').strip() == uid for col in rule.get('uid_columns') or []):
        return True
    if name and any(str(getattr(case, col, '') or '').strip().lower() == name
                    for col in rule.get('name_columns') or []):
        return True
    extra = case.extra_fields if isinstance(case.extra_fields, dict) else {}
    return bool(name and name in _answers_for(extra, rule.get('name_keys') or []))


def list_tab_case_ids(user, config=None):
    """[{'key', 'label', 'case_ids'}] for the Preventive list's extra tabs, for this officer."""
    config = config if config is not None else list_tabs_config()
    station = str(getattr(user, 'station_name', '') or '').strip().lower()
    cases = list(preventive_cases())
    in_station = [c for c in cases if not station or (c.station_name or '').strip().lower() == station]
    modules = set(preventive_modules())
    out = []
    for tab in config.get('tabs') or []:
        rule = tab.get('rule')
        if rule == 'involved':
            chosen = [c for c in cases if is_involved(c, user, config)]
        elif rule == 'station':
            chosen = in_station
        elif rule == 'standalone':
            chosen = [c for c in in_station if (c.module_key or '').strip().lower() in modules]
        else:
            chosen = []
        out.append({'key': tab.get('key') or '', 'label': tab.get('label') or '',
                    'icon': tab.get('icon') or '',
                    'allow_add': bool(tab.get('allow_add')),
                    'case_ids': [str(c.pk) for c in chosen]})
    return out
