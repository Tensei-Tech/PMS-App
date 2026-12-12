import logging
import re
from decimal import Decimal
from typing import List, Dict, Any, Optional, Tuple
from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from apps.muddemal.services.settings_service import DEFAULTS, get_setting, status_for
from apps.cases.models import CaseRecord
from apps.crimetab.models import SeizureRecords
from apps.muddemal.models import (
    MuddemalRegister,
    MuddemalProperty,
    MuddemalPropertyCategory,
    MuddemalPropertyMovement,
    MuddemalAuditLog,
    MuddemalConfig,
)
from apps.muddemal.services.id_generator import (
    generate_unique_property_uid,
    generate_unique_register_number,
)
from apps.muddemal.services.valuation_service import compute_item_value

logger = logging.getLogger(__name__)

# Fast memory cache to debounce high-frequency auto-sync calls (e.g. repeated page refreshes)
_LAST_SYNC_CACHE: Dict[str, float] = {}
SYNC_DEBOUNCE_SECONDS = 3.0


def resolve_source_module_info(case: CaseRecord) -> Tuple[str, str]:
    """
    Determines the normalized source module code and display name for a CaseRecord.
    Supports Crime (Form 1-5), Form 6, Prohibition, Gambling, NDPS, Theft, Two-Four Wheeler, etc.
    """
    mod_raw = str(getattr(case, 'module_key', '') or '').strip().lower()
    sub_raw = str(getattr(case, 'sub_category', '') or '').strip()
    extra = case.extra_fields if isinstance(case.extra_fields, dict) else {}
    crime_cat = str(extra.get('crimeCategory') or extra.get('category') or sub_raw).strip()

    # Dynamic lookup against MuddemalConfig connected_modules
    try:
        cfg = MuddemalConfig.objects.filter(config_key='connected_modules').first()
        if cfg and isinstance(cfg.config_value, list):
            for m in cfg.config_value:
                m_code = str(m.get('code', '')).lower()
                if m_code and m_code != 'all' and m_code == mod_raw:
                    return m['code'], m.get('display_name', m['code'].title())
    except Exception:
        pass

    # The source_modules setting's rules, in order: the case's module key,
    # or a word in its sub category / crime category
    sub_l, cat_l = sub_raw.lower(), crime_cat.lower()
    for rule in get_setting('source_modules').get('rules') or []:
        if not isinstance(rule, dict) or not rule.get('code'):
            continue
        words = [str(w).lower() for w in rule.get('words') or []]
        if mod_raw in (rule.get('module_keys') or []) or any(w and (w in sub_l or w in cat_l) for w in words):
            if sub_raw and rule.get('display_with_sub'):
                return rule['code'], str(rule['display_with_sub']).replace('{sub}', sub_raw)
            return rule['code'], rule.get('display') or rule['code'].replace('_', ' ').title()

    # Fallback
    display_name = sub_raw or crime_cat or mod_raw.replace('_', ' ').title() or 'PMS Source'
    mod_code = mod_raw if mod_raw else 'pms_source'
    return mod_code, display_name


def infer_property_category_code(
    name: str = '',
    desc: str = '',
    source_type: str = '',
    module_code: str = ''
) -> str:
    """
    Intelligently maps candidate property text and source module to one of the 21 backend categories:
    STOLEN_PROPERTY, RECOVERED_STOLEN_PROPERTY, SEIZED_PROPERTY, WEAPON, FIREARM, EXPLOSIVE,
    NARCOTIC, ALCOHOL, GAMBLING, CASH, GOLD_SILVER, JEWELLERY, VEHICLE, ELECTRONIC,
    COUNTERFEIT_CURRENCY, DOCUMENTS, BIOLOGICAL_SAMPLE, HAZARDOUS_CHEMICAL, WILDLIFE_FOREST,
    CYBER_DIGITAL_EVIDENCE, MISCELLANEOUS.
    The rules are the setting category_inference.rules, in order: the first
    whose source module, source type word or keyword matches wins.
    """
    combined = f"{name} {desc} {source_type} {module_code}".lower()
    kind = (source_type or '').lower()
    cfg = get_setting('category_inference')

    def has(words):
        return any(str(w).lower() in combined for w in (words or []))

    for rule in cfg.get('rules') or []:
        if not isinstance(rule, dict) or not rule.get('code'):
            continue
        if not (module_code in (rule.get('modules') or [])
                or any(str(t).lower() in kind for t in (rule.get('source_types') or []))
                or has(rule.get('keywords'))):
            continue
        unless = rule.get('unless')
        if isinstance(unless, dict) and unless.get('code') and has(unless.get('keywords')):
            return unless['code']
        return rule['code']
    return cfg.get('default') or 'SEIZED_PROPERTY'


def fsl_needed(cat_code: str, module_code: str = '') -> bool:
    """Whether a property copied in from a case needs FSL (settings:
    category_inference.fsl_required_categories / fsl_required_modules)."""
    cfg = get_setting('category_inference')
    return (cat_code in (cfg.get('fsl_required_categories') or [])
            or (bool(module_code) and module_code in (cfg.get('fsl_required_modules') or [])))


def _cat(role: str) -> str:
    """A category code the setting names: recovered / seized / stolen_untyped."""
    return get_setting('category_inference').get(f'{role}_category') or DEFAULTS['category_inference'][f'{role}_category']


def _crime_module() -> str:
    return get_setting('case_links').get('crime_source_module') or 'theft'


def parse_numeric_valuation(val_any: Any) -> Decimal:
    """Safely extracts clean decimal valuation from various string or number formats."""
    if val_any is None:
        return Decimal('0.00')
    if isinstance(val_any, (int, float, Decimal)):
        try:
            return round(Decimal(str(val_any)), 2)
        except Exception:
            return Decimal('0.00')

    cleaned = re.sub(r'[^\d.]', '', str(val_any)).strip()
    if not cleaned:
        return Decimal('0.00')
    try:
        return round(Decimal(cleaned), 2)
    except Exception:
        return Decimal('0.00')


def _at_path(extra: Dict[str, Any], path: str) -> Any:
    """extra_fields at a path: 'a.b' goes into objects, '.' is extra_fields itself."""
    if path == '.':
        return extra
    value: Any = extra
    for part in path.split('.'):
        if not isinstance(value, dict):
            return None
        value = value.get(part)
    return value


def _reader_value(spec: Any, item: Dict[str, Any], case: CaseRecord) -> Any:
    """A reader value: the first set key of the item, else of the case, else
    the default; money / quantity become numbers, text is trimmed and cut."""
    spec = spec if isinstance(spec, dict) else {'keys': [spec]}
    raw = None
    for k in spec.get('keys') or []:
        if item.get(k):
            raw = item.get(k)
            break
    if raw is None:
        for attr in spec.get('case') or []:
            if getattr(case, attr, None):
                raw = getattr(case, attr)
                break
    kind = spec.get('type')
    if kind == 'money':
        return parse_numeric_valuation(raw)
    if kind == 'quantity':
        return parse_numeric_valuation(raw if raw is not None else spec.get('default')) or Decimal('1.00')
    text = str(raw if raw is not None else spec.get('default', '')).strip()
    return text[:spec['max']] if spec.get('max') else text


def _read_case_json(reader, case, extra, mod_code, mod_display, seen, discovered) -> None:
    """One reader of the case_readers setting: the properties it finds in
    the case JSON, added to [discovered] unless already seen."""
    found = None
    for path in reader.get('paths') or []:
        found = _at_path(extra, path)
        if found:
            break
    if any(_at_path(extra, p) for p in reader.get('unless_paths') or []):
        return
    if reader.get('shape') == 'list':
        if not isinstance(found, list):
            return
        items = list(enumerate(found))
    else:
        if not isinstance(found, dict):
            return
        if reader.get('require_any') and not any(found.get(k) for k in reader['require_any']):
            return
        items = [(0, found)]

    incident = case.incident_date.date() if case.incident_date else timezone.now().date()
    for index, item in items:
        if not isinstance(item, dict):
            continue
        values = {name: _reader_value(spec, item, case) for name, spec in (reader.get('values') or {}).items()}
        flags = {}
        for name, spec in (reader.get('flags') or {}).items():
            raw = next((item.get(k) for k in spec.get('keys') or [] if item.get(k) is not None), None)
            yes = spec.get('yes')
            flags[name] = str(raw if raw is not None else '').lower() in yes if yes else bool(raw)
        fill = {**{k: str(v) for k, v in values.items()}, 'index': index, 'case_id': case.id}

        def pick(rule):
            if isinstance(rule, dict) and 'if' in rule:
                return rule['then'] if flags.get(rule['if']) else rule.get('else')
            return rule

        for out in reader.get('outputs') or []:
            if out.get('require') and not values.get(out['require']):
                continue
            desc = str(out.get('description', '')).format_map(fill).strip()
            category = str(pick(out.get('category')) or '')
            kind, _, arg = category.partition(':')
            if kind == 'role':
                cat_code = _cat(arg)
            elif kind == 'infer':
                cat_code = infer_property_category_code(name=desc, desc=desc, source_type=arg, module_code=mod_code)
            else:
                cat_code = arg or _cat('seized')
            sig_text = str(out['signature']).format_map(fill) if out.get('signature') else desc
            sig = (sig_text.lower(), cat_code)
            if sig in seen:
                continue
            seen.add(sig)

            qty = values.get(out['quantity']) if out.get('quantity') else Decimal('1.00')
            value = values.get(out['value']) if out.get('value') else Decimal('0.00')
            unit_value = (round(value / qty, 2) if qty > 0 else value) if out.get('unit_value') == 'per_quantity' else value
            owner = ''
            for attr in (out.get('owner') or {}).get('case') or []:
                owner = owner or str(getattr(case, attr, '') or '')
            if not owner and (out.get('owner') or {}).get('value'):
                owner = str(values.get(out['owner']['value']) or '')
            module = out.get('source_module') or 'case'
            if module == 'case_crime':
                module = _crime_module() if mod_code == 'crime' else mod_code
            elif module == 'case':
                module = mod_code
            fsl = out.get('fsl') or 'none'
            title = str(out.get('title', '')).format_map(fill).strip()
            discovered.append({
                'source_module': module,
                'source_module_display_name': out.get('source_display') or mod_display,
                'source_record_id': str(out.get('source_id', '')).format_map(fill),
                'source_table': out.get('source_table', ''),
                'title': title[:out['title_max']] if out.get('title_max') else title,
                'description': desc,
                'seized_from': str(values.get(out.get('seized_from')) or '') if out.get('seized_from') else '',
                'owner_name': owner,
                'quantity': qty,
                'unit': out.get('unit') or 'Numbers',
                'unit_value': unit_value,
                'total_item_value': value,
                'property_category_code': cat_code,
                'property_status': status_for(pick(out.get('status')) or 'on_new_seizure'),
                'fsl_required': (fsl_needed(cat_code) if fsl == 'category'
                                 else fsl_needed(cat_code, mod_code) if fsl == 'category_module' else False),
                'seizure_date': incident,
                'raw_source': out.get('raw_source', ''),
            })


def discover_all_case_source_properties(case: CaseRecord) -> List[Dict[str, Any]]:
    """
    Comprehensively discovers all eligible seized, stolen, or recovered property entries
    originating from any PMS module for a given CaseRecord:
    1. Relational database table `seizure_records`
    2. Case JSON `extra_fields.stolenProperties` / `stolenProperty`
    3. Case JSON `extra_fields.recoveredProperties`
    4. Module-specific JSON keys (prohibition_details, gambling_details, ndps_details, two_four_wheeler)
    5. Case JSON `extra_fields.seizures` (if not already captured in table)
    6. Case JSON `extra_fields.muddemalItems`

    Returns deduplicated candidate property dictionaries with stable source identifiers.
    """
    discovered: List[Dict[str, Any]] = []
    seen_signatures = set()  # To avoid duplicate candidates inside the same case

    mod_code, mod_display = resolve_source_module_info(case)
    case_ref_text = case.case_number or case.title or f"Case #{case.id}"

    # 1. Discover from `seizure_records` database table
    try:
        db_seizures = SeizureRecords.objects.filter(case=case).order_by('seizure_id')
        for s in db_seizures:
            src_id = f"seizure_{s.seizure_id}"
            person_name = s.name
            if not person_name and s.seized_from_person:
                person_name = s.seized_from_person.name

            desc_text = (s.description or s.object_name or 'Seized Property').strip()
            title_text = (s.object_name or (desc_text[:50] if desc_text else 'Seized Item')).strip()
            cat_code = infer_property_category_code(
                name=title_text,
                desc=desc_text,
                source_type='seizure',
                module_code=mod_code
            )

            # Deduplication key for intra-case
            sig = (desc_text.lower(), cat_code)
            if sig in seen_signatures:
                continue
            seen_signatures.add(sig)

            seizure_dt = s.created_at.date() if s.created_at else (
                case.incident_date.date() if case.incident_date else timezone.now().date()
            )

            needs_fsl = fsl_needed(cat_code)

            discovered.append({
                'source_module': mod_code,
                'source_module_display_name': mod_display,
                'source_record_id': src_id,
                'source_table': 'seizure_records',
                'title': title_text,
                'description': desc_text,
                'seized_from': person_name or '',
                'owner_name': case.complainant or '',
                'quantity': Decimal('1.00'),
                'unit': 'Numbers',
                'unit_value': Decimal('0.00'),
                'total_item_value': Decimal('0.00'),
                'property_category_code': cat_code,
                'property_status': status_for('on_new_seizure'),
                'fsl_required': needs_fsl,
                'seizure_date': seizure_dt,
                'raw_source': 'Database (seizure_records table)',
            })
    except Exception as e:
        logger.warning(f"Error reading SeizureRecords for case {case.id}: {e}")

    # 2. Discover from `extra_fields` JSON: the readers of the case_readers setting
    extra = case.extra_fields if isinstance(case.extra_fields, dict) else {}
    for reader in get_setting('case_readers') or []:
        if isinstance(reader, dict):
            _read_case_json(reader, case, extra, mod_code, mod_display, seen_signatures, discovered)

    return discovered


def _synced_values(prop: MuddemalProperty) -> tuple:
    """What a sync may change on a property (the time of the sync itself aside)."""
    extra = prop.extra_fields if isinstance(prop.extra_fields, dict) else {}
    return (
        prop.source_module, prop.source_record_id, prop.description, prop.property_category_id,
        prop.property_status, prop.total_item_value, prop.valuation_status, prop.seized_from, prop.owner_name,
        {k: v for k, v in extra.items() if k != 'last_synced_at'},
    )


@transaction.atomic
def sync_single_case_properties(case: CaseRecord, user_uid: str = '') -> List[MuddemalProperty]:
    """
    Idempotently synchronizes all candidate properties of a single CaseRecord into Muddemal.
    - Ensures a master MuddemalRegister exists for the CR case.
    - Idempotently creates or updates MuddemalProperty entries.
    - Guarantees zero duplicate properties.
    - Preserves existing chain-of-custody movements, FSL records, and disposal status.
    """
    from apps.core.tenancy import get_active_tenant_schema, set_tenant_schema
    active = get_active_tenant_schema()
    if not active or active == 'public':
        set_tenant_schema('maharashtra')

    candidates = discover_all_case_source_properties(case)
    if not candidates:
        return []

    # 1. Resolve or create MuddemalRegister for this CR case
    register = MuddemalRegister.objects.filter(cr_case=case).first()
    if not register:
        reg_no = generate_unique_register_number(case.station_name)
        register = MuddemalRegister.objects.create(
            muddemal_register_no=reg_no,
            police_station_id=case.station_name,
            station_name=case.station_name,
            cr_case=case,
            cr_number_snapshot=case.case_number or case.title or f"CR-{case.id}",
            registration_date=case.incident_date.date() if case.incident_date else timezone.now().date(),
            investigating_officer_id=case.assigned_officer_uid or '',
            investigating_officer_name=case.assigned_officer or '',
            record_status='Active',
            remarks=f"Auto-created Muddemal Register for CR {case.case_number or case.id}",
            created_by=user_uid or 'auto_sync',
        )

    # Cache active property categories
    categories_cache = {c.category_code: c for c in MuddemalPropertyCategory.objects.all()}
    default_cat = categories_cache.get(_cat('seized')) or MuddemalPropertyCategory.objects.first()
    if not default_cat:
        default_cat, _ = MuddemalPropertyCategory.objects.get_or_create(
            category_code=_cat('seized'),
            defaults={
                'category_name': 'Seized Property',
                'display_order': 11,
                'is_active': True,
            }
        )
        categories_cache[_cat('seized')] = default_cat

    synced_properties = []
    existing = list(MuddemalProperty.objects.filter(muddemal_record=register))

    for item in candidates:
        src_mod = item['source_module']
        src_id = item['source_record_id']
        desc = item['description']
        cat_code = item['property_category_code']
        cat_obj = categories_cache.get(cat_code, default_cat)
        if not cat_obj:
            cat_obj, _ = MuddemalPropertyCategory.objects.get_or_create(
                category_code=cat_code or _cat('seized'),
                defaults={
                    'category_name': (cat_code or _cat('seized')).replace('_', ' ').title(),
                    'display_order': 99,
                    'is_active': True,
                }
            )
            categories_cache[cat_obj.category_code] = cat_obj

        # 2. Strict Deduplication Lookup:
        # Check by (muddemal_record, source_record_id) OR by (muddemal_record, description, category)
        prop = next((p for p in existing if p.source_record_id == src_id), None) or next(
            (p for p in existing if p.description == desc and p.property_category_id == cat_obj.id), None)

        tot_val = compute_item_value(item['quantity'], item['unit_value'], item['total_item_value'])

        if prop:
            # Update source references and description if modified in source, preserve custody/lifecycle
            before = _synced_values(prop)
            prop.source_module = src_mod
            prop.source_record_id = src_id
            prop.description = desc
            if cat_obj and prop.property_category_id != cat_obj.id:
                prop.property_category = cat_obj
            if item.get('property_status') and prop.property_status != item['property_status']:
                prop.property_status = item['property_status']
            if tot_val > 0:
                prop.total_item_value = tot_val
                prop.valuation_status = 'Assessed'
            if item.get('seized_from') and not prop.seized_from:
                prop.seized_from = item['seized_from']
            if item.get('owner_name') and not prop.owner_name:
                prop.owner_name = item['owner_name']

            # Inject source metadata into extra_fields
            extra_f = prop.extra_fields if isinstance(prop.extra_fields, dict) else {}
            extra_f.update({
                'source_module_id': src_mod,
                'source_module_display_name': item['source_module_display_name'],
                'source_table': item['source_table'],
                'original_record_id': str(case.id),
                'original_record_reference': case.case_number or case.title,
                'auto_fetched': True,
                'last_synced_at': timezone.now().isoformat(),
            })
            prop.extra_fields = extra_f
            # This runs on every page load: write only what the source changed
            if _synced_values(prop) != before:
                prop.save()
            synced_properties.append(prop)
        else:
            # 3. Create new MuddemalProperty
            prop_uid, serial_no = generate_unique_property_uid(register)

            extra_meta = {
                'source_module_id': src_mod,
                'source_module_display_name': item['source_module_display_name'],
                'source_table': item['source_table'],
                'original_record_id': str(case.id),
                'original_record_reference': case.case_number or case.title,
                'auto_fetched': True,
                'first_synced_at': timezone.now().isoformat(),
            }

            new_prop = MuddemalProperty.objects.create(
                property_uid=prop_uid,
                muddemal_record=register,
                source_module=src_mod,
                source_record_id=src_id,
                property_category=cat_obj,
                property_serial_no=serial_no,
                description=desc,
                quantity=item['quantity'],
                unit=item['unit'],
                unit_value=item['unit_value'],
                total_item_value=tot_val,
                valuation_status='Assessed' if tot_val > 0 else 'Pending',
                owner_name=item['owner_name'],
                seized_from=item['seized_from'],
                seizure_date=item['seizure_date'],
                property_status=item['property_status'],
                fsl_required=item['fsl_required'],
                remarks=f"Auto-fetched from {item['source_module_display_name']} ({item['source_table']})",
                extra_fields=extra_meta,
                created_by=user_uid or 'auto_sync',
            )

            # 4. Automatically create initial custody movement: Inward into Muddemal Room
            custody = get_setting('custody')
            MuddemalPropertyMovement.objects.create(
                property=new_prop,
                from_location=item.get('seized_from') or 'Seizure Spot',
                to_location=custody['room'],
                movement_type=custody['inward_movement_type'],
                responsible_officer=case.assigned_officer or 'Muddemal In-Charge',
                reference_no=register.muddemal_register_no,
                remarks=f"Initial custody intake from {item['source_module_display_name']}",
                created_by=user_uid or 'auto_sync',
            )

            # 5. Audit Log
            MuddemalAuditLog.objects.create(
                property=new_prop,
                muddemal_record=register,
                action='AUTO_FETCH_DISCOVERY',
                performed_by=user_uid or 'auto_sync',
                performed_by_name='Muddemal Auto-Fetch Engine',
                details={
                    'source_module': src_mod,
                    'source_record_id': src_id,
                    'property_uid': prop_uid,
                    'valuation': float(tot_val),
                    'category': cat_obj.category_code,
                    'case_number': case.case_number or case.title,
                }
            )
            synced_properties.append(new_prop)
            existing.append(new_prop)

    return synced_properties


def sync_all_source_module_properties(
    station_name: Optional[str] = None,
    user=None,
    force: bool = False
) -> Dict[str, Any]:
    """
    Centralized auto-fetch engine for Digital Muddemal.
    Finds all eligible CaseRecord instances with properties in:
    - `seizure_records` table
    - `extra_fields` (stolenProperties, recoveredProperties, gambling, prohibition, ndps, vehicles)
    Filters by station_name and user station boundaries.
    Idempotently synchronizes properties into PostgreSQL with verified deduplication.
    """
    cache_key = f"sync_{station_name or 'ALL'}"
    now_ts = timezone.now().timestamp()
    if not force and cache_key in _LAST_SYNC_CACHE:
        if (now_ts - _LAST_SYNC_CACHE[cache_key]) < SYNC_DEBOUNCE_SECONDS:
            return {'status': 'debounced', 'message': 'Recently synced'}

    _LAST_SYNC_CACHE[cache_key] = now_ts

    # 1. Query all eligible CaseRecords
    # A case is eligible if it has related SeizureRecords or property keys in extra_fields
    seizure_case_ids = set(SeizureRecords.objects.values_list('case_id', flat=True))

    prop_query = (
        Q(id__in=list(seizure_case_ids)) |
        (Q(extra_fields__has_key='stolenProperties') & ~Q(extra_fields__stolenProperties=[]) & ~Q(extra_fields__stolenProperties=None)) |
        (Q(extra_fields__has_key='stolenProperty') & ~Q(extra_fields__stolenProperty={}) & ~Q(extra_fields__stolenProperty=None)) |
        (Q(extra_fields__has_key='recoveredProperties') & ~Q(extra_fields__recoveredProperties=[]) & ~Q(extra_fields__recoveredProperties=None)) |
        (Q(extra_fields__has_key='two_four_wheeler') & ~Q(extra_fields__two_four_wheeler={}) & ~Q(extra_fields__two_four_wheeler=None)) |
        (Q(extra_fields__has_key='vehicle_details') & ~Q(extra_fields__vehicle_details={}) & ~Q(extra_fields__vehicle_details=None)) |
        (Q(extra_fields__has_key='vehicleStolen') & ~Q(extra_fields__vehicleStolen={}) & ~Q(extra_fields__vehicleStolen=None)) |
        (Q(extra_fields__has_key='gambling_details') & ~Q(extra_fields__gambling_details={}) & ~Q(extra_fields__gambling_details=None)) |
        (Q(extra_fields__has_key='gambling') & ~Q(extra_fields__gambling={}) & ~Q(extra_fields__gambling=None)) |
        (Q(extra_fields__has_key='prohibition_details') & ~Q(extra_fields__prohibition_details={}) & ~Q(extra_fields__prohibition_details=None)) |
        (Q(extra_fields__has_key='prohibition') & ~Q(extra_fields__prohibition={}) & ~Q(extra_fields__prohibition=None)) |
        (Q(extra_fields__has_key='ndps_details') & ~Q(extra_fields__ndps_details={}) & ~Q(extra_fields__ndps_details=None)) |
        (Q(extra_fields__has_key='ndps') & ~Q(extra_fields__ndps={}) & ~Q(extra_fields__ndps=None)) |
        (Q(extra_fields__has_key='seizures') & ~Q(extra_fields__seizures=[]) & ~Q(extra_fields__seizures=None)) |
        (Q(extra_fields__has_key='seizure_records') & ~Q(extra_fields__seizure_records=[]) & ~Q(extra_fields__seizure_records=None)) |
        (Q(extra_fields__commonForm__has_key='seizures') & ~Q(extra_fields__commonForm__seizures=[]) & ~Q(extra_fields__commonForm__seizures=None)) |
        (Q(extra_fields__has_key='seizure_description') & ~Q(extra_fields__seizure_description='') & ~Q(extra_fields__seizure_description=None)) |
        (Q(extra_fields__has_key='object_name') & ~Q(extra_fields__object_name='') & ~Q(extra_fields__object_name=None))
    )

    cases_qs = CaseRecord.objects.filter(prop_query)

    # 2. Filter by station permissions
    if station_name and station_name.strip().upper() not in ['ALL', 'ALL STATIONS', 'ALL_STATIONS', 'ALL POLICE STATIONS']:
        cases_qs = cases_qs.filter(station_name=station_name)
    elif user and not (getattr(user, 'is_superuser', False) or getattr(user, 'is_staff', False)):
        st_name = getattr(user, 'station_name', '')
        add_st = getattr(user, 'additional_stations', []) or []
        allowed_stations = [s for s in [st_name] + add_st if s]
        if allowed_stations:
            cases_qs = cases_qs.filter(station_name__in=allowed_stations)

    total_cases = 0
    total_properties_synced = 0
    sources_breakdown: Dict[str, int] = {}

    for c in cases_qs.iterator():
        total_cases += 1
        props = sync_single_case_properties(c)
        total_properties_synced += len(props)
        for p in props:
            sources_breakdown[p.source_module] = sources_breakdown.get(p.source_module, 0) + 1

    return {
        'status': 'success',
        'cases_evaluated': total_cases,
        'properties_synced': total_properties_synced,
        'sources_breakdown': sources_breakdown,
        'timestamp': timezone.now().isoformat(),
    }


def get_connected_source_modules_metadata() -> List[Dict[str, Any]]:
    """
    Returns the backend database-managed catalog of all connected PMS modules supporting seized property entries.
    Loads dynamically from MuddemalConfig ('connected_modules') with zero hardcoding.
    """
    try:
        cfg = MuddemalConfig.objects.filter(config_key='connected_modules').first()
        if cfg and isinstance(cfg.config_value, list) and len(cfg.config_value) > 0:
            return [m for m in cfg.config_value if m.get('is_active', True)]
    except Exception as e:
        logger.warning(f"Failed to load connected_modules from MuddemalConfig: {e}")

    return [
        {
            'code': 'all',
            'display_name': 'All PMS Modules',
            'description': 'Aggregated view of properties across all PMS modules',
            'icon': 'hub_outlined',
            'is_active': True,
        },
        {
            'code': 'crime',
            'display_name': 'Crime (Form I to V)',
            'description': 'Seized and stolen property from general IPC/BNS crime registrations',
            'icon': 'local_police_rounded',
            'is_active': True,
        },
        {
            'code': 'prohibition',
            'display_name': 'Prohibition',
            'description': 'Liquor, bottles, bulk wash, and vehicle seizures under Bombay Prohibition Act',
            'icon': 'liquor_rounded',
            'is_active': True,
        },
        {
            'code': 'gambling',
            'display_name': 'Gambling',
            'description': 'Cash, playing cards, charts, and tokens seized under Gambling Prevention Act',
            'icon': 'casino_rounded',
            'is_active': True,
        },
        {
            'code': 'ndps',
            'display_name': 'NDPS (Narcotics)',
            'description': 'Ganja, charas, MD, and psychotropic substances with mandatory FSL',
            'icon': 'medication_rounded',
            'is_active': True,
        },
        {
            'code': 'theft',
            'display_name': 'Theft / Burglary',
            'description': 'Stolen and recovered gold, cash, and articles from HBT and theft cases',
            'icon': 'lock_open_rounded',
            'is_active': True,
        },
        {
            'code': 'two_four_wheeler',
            'display_name': 'Two / Four Wheeler',
            'description': 'Stolen and recovered motorcycles, cars, and vehicles',
            'icon': 'directions_car_rounded',
            'is_active': True,
        },
        {
            'code': 'weapons',
            'display_name': 'Arms Act / Weapons',
            'description': 'Pistols, revolvers, cartridges, swords, and knives seized under Arms Act',
            'icon': 'gavel_rounded',
            'is_active': True,
        },
        {
            'code': 'form_6',
            'display_name': 'Form VI (Special Acts)',
            'description': 'Property seized under various Special and Local Laws (SLL)',
            'icon': 'description_rounded',
            'is_active': True,
        },
        {
            'code': 'manual',
            'display_name': 'Direct Muddemal Entry',
            'description': 'Directly registered properties inside Muddemal Register',
            'icon': 'post_add_rounded',
            'is_active': True,
        },
    ]
