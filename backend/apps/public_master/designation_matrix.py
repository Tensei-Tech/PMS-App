"""
Which designations may hold which admin role, from the
PMS Police Admin Role / Designation Matrix (4-Level Admin Matrix).

MUST     - normally the primary designation for that admin level.
OPTIONAL - allowed when the officer's posting supports it.
NEVER    - not given that admin level.

One designation can be allowed at several levels. A spelling variant of a
designation (e.g. "Addl. SP" for "Add.SP") follows the same row.
"""
MUST, OPTIONAL, NEVER = 'must', 'optional', 'never'

ADMIN_ROLES = ('state_admin', 'district_admin', 'division_admin', 'station_admin')

#              State      District   Division   Station
MATRIX = {
    'DG':     (MUST,     NEVER,     NEVER,     NEVER),
    'ADG':    (MUST,     OPTIONAL,  NEVER,     NEVER),
    'IG':     (MUST,     OPTIONAL,  NEVER,     NEVER),
    'DIG':    (MUST,     OPTIONAL,  OPTIONAL,  NEVER),
    'CP':     (OPTIONAL, MUST,      OPTIONAL,  NEVER),
    'SP':     (OPTIONAL, MUST,      OPTIONAL,  NEVER),
    'SSP':    (OPTIONAL, MUST,      OPTIONAL,  NEVER),
    'Add.SP': (OPTIONAL, OPTIONAL,  MUST,      NEVER),
    'Add.CP': (OPTIONAL, OPTIONAL,  MUST,      NEVER),
    'DCP':    (OPTIONAL, MUST,      MUST,      NEVER),
    'ACP':    (NEVER,    OPTIONAL,  MUST,      NEVER),
    'DySP':   (NEVER,    OPTIONAL,  MUST,      NEVER),
    'SDPO':   (NEVER,    OPTIONAL,  MUST,      NEVER),
    'PI':     (NEVER,    OPTIONAL,  OPTIONAL,  MUST),
    'API':    (NEVER,    NEVER,     OPTIONAL,  MUST),
    'PSI':    (NEVER,    NEVER,     OPTIONAL,  MUST),
    'SI':     (NEVER,    NEVER,     OPTIONAL,  MUST),
    'SHO':    (NEVER,    NEVER,     NEVER,     MUST),
}

SPELLINGS = {
    'DGP': 'DG',
    'ADGP': 'ADG',
    'Addl.SP': 'Add.SP',
    'Addl. SP': 'Add.SP',
    'Addl. CP': 'Add.CP',
    'Addl.CP': 'Add.CP',
    'Dy. SP': 'DySP',
    'Station Head': 'SHO',
    'SP/Addl. SP': 'SP',
    'SP/Addl.SP': 'SP',
}


def rules_for(code):
    """The matrix row for a designation code (or its spelling variant), or None."""
    return MATRIX.get(SPELLINGS.get(code, code))


def admin_fields(code, allowed_categories=()):
    """
    Designation field values for a matrix row: the four is_*_admin_allowed
    flags and allowed_admin_roles (MUST levels first, so the app pre-selects
    the primary one), plus 'admin_officer' in allowed_categories.
    """
    row = rules_for(code)
    if row is None:
        return None
    must = [role for role, rule in zip(ADMIN_ROLES, row) if rule == MUST]
    optional = [role for role, rule in zip(ADMIN_ROLES, row) if rule == OPTIONAL]
    categories = [c for c in allowed_categories if c != 'admin_officer']
    if 'field_officer' not in categories and code not in ('DG', 'DGP', 'ADG', 'ADGP'):
        categories.insert(0, 'field_officer')
    categories.append('admin_officer')
    return {
        'is_state_admin_allowed': row[0] != NEVER,
        'is_district_admin_allowed': row[1] != NEVER,
        'is_division_admin_allowed': row[2] != NEVER,
        'is_station_admin_allowed': row[3] != NEVER,
        'allowed_admin_roles': must + optional,
        'allowed_categories': categories,
    }


def apply_matrix(designation_model):
    """Update every existing designation row that the matrix covers."""
    updated = 0
    for designation in designation_model.objects.all():
        fields = admin_fields(designation.code, designation.allowed_categories or [])
        if fields is None:
            continue
        for name, value in fields.items():
            setattr(designation, name, value)
        designation.save(update_fields=list(fields))
        updated += 1
    return updated


# A city (police commissionerate) admin, and everyone a city admin onboards,
# holds one of these designations.
CITY_DESIGNATIONS = ('DG', 'ADG', 'CP', 'Jt.CP', 'Addl. CP', 'DCP', 'ACP', 'PI', 'API', 'PSI')


def _designation_key(value):
    return ''.join(ch for ch in str(value or '').upper() if ch.isalnum())


_CITY_KEYS = {_designation_key(d) for d in CITY_DESIGNATIONS} | {'ADDCP', 'JOINTCP'}


def is_city_designation(value):
    """True for a city designation, whatever its spacing or dots ('Addl.CP', 'JT. CP')."""
    return _designation_key(value) in _CITY_KEYS


# A City Admin account itself is held by a CP, a Jt.CP or an Addl. CP only.
CITY_ADMIN_DESIGNATIONS = ('CP', 'Jt.CP', 'Addl. CP')

_CITY_ADMIN_KEYS = {_designation_key(d) for d in CITY_ADMIN_DESIGNATIONS} | {'ADDCP', 'JOINTCP'}


def is_city_admin_designation(value):
    """True for CP, Jt.CP or Addl. CP, whatever its spacing or dots ('JT. CP', 'Add.CP')."""
    return _designation_key(value) in _CITY_ADMIN_KEYS


# A district admin, and everyone a district admin onboards, holds one of these.
DISTRICT_DESIGNATIONS = ('DG', 'ADG', 'IG', 'DIG', 'SP', 'Addl. SP', 'SDPO', 'PI', 'API', 'PSI')

_DISTRICT_KEYS = {_designation_key(d) for d in DISTRICT_DESIGNATIONS} | {'ADDSP', 'SPADDLSP', 'SPADDSP'}


def is_district_designation(value):
    """True for a district designation, whatever its spacing or dots ('Add.SP', 'ADDL SP')."""
    return _designation_key(value) in _DISTRICT_KEYS


# A District Admin account itself is held by an SP or an Addl. SP only. The
# app offers both as one option, 'SP/Addl. SP'; either one alone still passes.
DISTRICT_ADMIN_DESIGNATIONS = ('SP/Addl. SP',)

_DISTRICT_ADMIN_KEYS = {'SP', 'ADDLSP', 'ADDSP', 'SPADDLSP', 'SPADDSP'}


def is_district_admin_designation(value):
    """True for SP or Addl. SP, whatever its spacing or dots ('Add.SP', 'ADDL SP')."""
    return _designation_key(value) in _DISTRICT_ADMIN_KEYS


# A Station Head is a PI, an API or a PSI only.
STATION_HEAD_DESIGNATIONS = ('PI', 'API', 'PSI')

_STATION_HEAD_KEYS = {_designation_key(d) for d in STATION_HEAD_DESIGNATIONS}


def is_station_head_designation(value):
    """True for PI, API or PSI, whatever its spacing or dots."""
    return _designation_key(value) in _STATION_HEAD_KEYS


# A Division Admin account itself is held by a DCP, an ACP (city) or an
# SDPO (district) only.
DIVISION_ADMIN_DESIGNATIONS = ('DCP', 'ACP', 'SDPO')

_DIVISION_ADMIN_KEYS = {_designation_key(d) for d in DIVISION_ADMIN_DESIGNATIONS}


def is_division_admin_designation(value):
    """True for DCP, ACP or SDPO, whatever its spacing or dots."""
    return _designation_key(value) in _DIVISION_ADMIN_KEYS


# Officers a Station Head creates for their own station (Station Command
# Panel -> Create Officers): only the ranks below the head's own rank. A PI
# head gets API, PSI and the four pairs; an API head gets PSI and the pairs;
# any other head gets ASI / WASI, HC / WHC, NPC / WNPC, PC / WPC.
STATION_OFFICER_DESIGNATIONS = ('ASI', 'WASI', 'HC', 'WHC', 'NPC', 'WNPC', 'PC', 'WPC')
_RANKS_ABOVE_ASI = ('PI', 'API', 'PSI')


def station_officer_designations(head_designation):
    """The ranks a Station Head of this designation may create."""
    key = _designation_key(head_designation)
    if key in _RANKS_ABOVE_ASI:
        return _RANKS_ABOVE_ASI[_RANKS_ABOVE_ASI.index(key) + 1:] + STATION_OFFICER_DESIGNATIONS
    return STATION_OFFICER_DESIGNATIONS


def is_station_officer_designation(value, head_designation):
    """True when a Station Head of head_designation may create this rank."""
    key = _designation_key(value)
    return key in {_designation_key(d) for d in station_officer_designations(head_designation)}
