from types import SimpleNamespace
import logging
import jwt
from datetime import datetime, timedelta, timezone
from django.conf import settings
from django.core.cache import cache
from django.db import transaction
from rest_framework import status, views, permissions
from rest_framework.response import Response

from apps.core.tenancy import set_tenant_schema, provision_state_schema, get_active_tenant_schema
from apps.core.permissions import check_dynamic_permission
from apps.authentication.approval_scope import (
    DISTRICT, DIVISION, MASTER, OFFICER, STATE, STATION, can_manage_account, caller_level, in_jurisdiction, role_level,
)
from apps.public_master.models import MasterUser, StateRegistry, Role, RolePermission, UserRoleMapping
from apps.users.models import OfficerProfile
from apps.stations.models import SuperAdmin, District, DistrictAdmin, PoliceStation

logger = logging.getLogger(__name__)


def generate_tokens_for_user(uid: str, email: str, role_id: str, state_code: str = 'MH', user_type: str = 'officer', extra_claims: dict = None):
    """
    Generates backend JWT access token and refresh token.
    """
    now = datetime.now(timezone.utc)
    access_payload = {
        'uid': str(uid),
        'user_id': str(uid),
        'email': email,
        'role_id': role_id,
        'state_code': state_code,
        'user_type': user_type,
        'exp': now + timedelta(days=1),
        'iat': now,
    }
    if extra_claims:
        access_payload.update(extra_claims)

    refresh_payload = {
        'uid': str(uid),
        'user_id': str(uid),
        'type': 'refresh',
        'exp': now + timedelta(days=30),
        'iat': now,
    }

    access_token = jwt.encode(access_payload, settings.SECRET_KEY, algorithm='HS256')
    refresh_token = jwt.encode(refresh_payload, settings.SECRET_KEY, algorithm='HS256')

    return {
        'access_token': access_token,
        'refresh_token': refresh_token,
        'access': access_token,
        'refresh': refresh_token,
    }


from apps.authentication.otp_service import OTPService


class SendOTPView(views.APIView):
    """
    Compliant OTP Dispatch API for Email and SMS using NIC Gateway / Dev Mode.
    """
    permission_classes = [permissions.AllowAny]

    def post(self, request):
        email = request.data.get('email', '').strip().lower()
        phone = request.data.get('phone', '').strip()
        otp_type = request.data.get('type', 'email')

        if otp_type == 'email' and email:
            OTPService.send_email_otp(email, '123456')
            return Response({'message': f'OTP dispatched to {email}'}, status=status.HTTP_200_OK)
        elif otp_type == 'sms' and phone:
            OTPService.send_sms_otp(phone, '123456')
            return Response({'message': f'OTP dispatched to {phone}'}, status=status.HTTP_200_OK)

        return Response({'error': 'Valid email or phone number required.'}, status=status.HTTP_400_BAD_REQUEST)


class CheckContactExistsView(views.APIView):
    """
    Check if an email address or phone number is already registered in PostgreSQL database.
    """
    permission_classes = [permissions.AllowAny]

    def get(self, request):
        return self._handle_check(request.query_params)

    def post(self, request):
        return self._handle_check(request.data)

    def _handle_check(self, data):
        email = data.get('email', '').strip().lower()
        phone = data.get('phone', '').strip()

        email_exists = False
        phone_exists = False
        is_biometric_enabled = False

        if email:
            email_exists = MasterUser.objects.filter(email=email).exists() or OfficerProfile.objects.filter(email=email).exists()
            off = OfficerProfile.objects.filter(email=email).first()
            if off:
                is_biometric_enabled = bool(getattr(off, 'is_biometric_enabled', False))

        if phone:
            phone_exists = MasterUser.objects.filter(phone=phone).exists() or OfficerProfile.objects.filter(phone=phone).exists()

        return Response({
            'exists': email_exists or phone_exists,
            'email_exists': email_exists,
            'phone_exists': phone_exists,
            'is_biometric_enabled': is_biometric_enabled,
        }, status=status.HTTP_200_OK)


def _state_logo_url(state_code):
    """The state's branding logo (URL or base64), or None."""
    try:
        return StateRegistry.objects.filter(state_code=state_code).values_list(
            'department_logo_url', flat=True).first() or None
    except Exception as e:
        logger.warning(f"[LoginView] State logo lookup failed: {e}")
        return None


def _check_division_stations(stations, district_name, division_name):
    """
    Why a division's police stations can't be used, or None. Each must be a
    station of the division's district or city (when that district has
    stations on record) and must not already belong to another division there.
    """
    from django.db.models import Q
    if not stations:
        return None
    district = (district_name or '').strip()
    try:
        with transaction.atomic():
            known = {s.casefold(): s for s in PoliceStation.objects.filter(
                Q(district__name__iexact=district) | Q(district_name__iexact=district)
            ).values_list('station_name', flat=True)}
    except Exception:
        known = {}
    if known:
        for name in stations:
            if name.casefold() not in known:
                return f'"{name}" is not a police station of {district}.'
    wanted = {s.casefold() for s in stations}
    division = (division_name or '').strip().casefold()
    try:
        with transaction.atomic():
            others = OfficerProfile.objects.filter(
                role_id='division_admin', district__iexact=district,
                account_status__in=['active', 'approved', 'pending_approval', 'pending'],
            ).only('division_name', 'zone', 'additional_stations')
            for other in others:
                other_division = (other.division_name or other.zone or '').strip()
                if other_division.casefold() == division:
                    continue  # the same division may have several admins
                taken = wanted & {s.casefold() for s in (other.additional_stations or []) if isinstance(s, str)}
                if taken:
                    return f'"{sorted(taken)[0]}" already belongs to the division {other_division}.'
    except Exception as e:
        logger.warning(f"[Register] Division station check skipped: {e}")
    return None


def _optional_caller(request):
    """The logged-in user behind an optional Bearer token, or None."""
    from apps.authentication.authentication import PrimaryJWTAuthentication
    try:
        result = PrimaryJWTAuthentication().authenticate(request)
    except Exception:
        return None
    return result[0] if result else None


class RegisterView(views.APIView):
    """
    Primary Registration API endpoint: POST /api/v1/auth/register/
    """
    authentication_classes = []
    permission_classes = [permissions.AllowAny]

    def post(self, request):
        try:
            data = request.data
            email = data.get('email', '').strip().lower()
            password = data.get('password', '')
            full_name = data.get('full_name') or data.get('name', '')
            role_id = data.get('role_id', 'officer')
            state_code = data.get('state_code', 'MH').upper()
            district_name = data.get('district', '')
            district_id = data.get('district_id', '')
            station_name = data.get('station_name', '')
            station_id = data.get('station_id', '')
            badge_number = data.get('badge_number', '')
            designation = data.get('designation', '')
            phone = data.get('phone', '').strip()
            gender = (data.get('gender') or '').strip() or None
            personal_email = (data.get('personal_email') or '').strip().lower()

            if not email or not password:
                return Response({'error': 'Email and password are required.'}, status=status.HTTP_400_BAD_REQUEST)

            # Global duplicate email and phone validations
            if MasterUser.objects.filter(email=email).exists() or OfficerProfile.objects.filter(email=email).exists():
                return Response({'error': f'An account with email "{email}" already exists.'}, status=status.HTTP_400_BAD_REQUEST)

            if phone and (MasterUser.objects.filter(phone=phone).exists() or OfficerProfile.objects.filter(phone=phone).exists()):
                return Response({'error': f'An account with phone number "{phone}" already exists.'}, status=status.HTTP_400_BAD_REQUEST)

            # An admin onboarding someone sends their own token; everyone else is anonymous.
            caller = _optional_caller(request)
            caller_lvl = caller_level(caller)

            # Master Admins are created only by an existing Master Admin.
            if role_id == 'master_admin' and caller_lvl < MASTER:
                return Response({
                    'error': 'Master Admin accounts cannot be created via public self-registration.'
                }, status=status.HTTP_403_FORBIDDEN)

            # State Admins are onboarded only by a Master Admin or an existing State Admin.
            if role_id in ['state_admin', 'state_super_admin'] and caller_lvl < STATE:
                return Response({
                    'error': 'State Admin accounts cannot be created via public self-registration. State Admins are onboarded directly by a Master Admin or existing State Admin.'
                }, status=status.HTTP_400_BAD_REQUEST)

            # Require unit matching the role dynamically from module_settings
            if role_id not in ['master_admin', 'state_super_admin']:
                from apps.crimetab.models import ModuleSetting

                def _get_setting_val(key, default):
                    s = ModuleSetting.objects.filter(module_key='rti', setting_key=key).first()
                    if s and s.setting_value is not None:
                        return s.setting_value.strip()
                    return default

                station_roles = [r.strip() for r in _get_setting_val('scope_station_roles', 'officer,station_admin,station_head').split(',') if r.strip()]
                division_roles = [r.strip() for r in _get_setting_val('scope_division_roles', 'division_admin,supervisor').split(',') if r.strip()]
                district_roles = [r.strip() for r in _get_setting_val('scope_district_roles', 'district_admin').split(',') if r.strip()]

                division_val = str(data.get('division_name') or data.get('division') or data.get('division_id')
                                   or data.get('zone') or '').strip()
                district_val = str(data.get('district') or data.get('district_name') or data.get('district_id') or '').strip()
                station_val = str(data.get('station_name') or data.get('station_id') or '').strip()

                if role_id in station_roles:
                    if not station_val:
                        no_st_msg = _get_setting_val('no_station_message', 'No police station assigned to the logged-in user.')
                        return Response({'error': no_st_msg}, status=status.HTTP_400_BAD_REQUEST)
                elif role_id in division_roles:
                    if not division_val:
                        no_div_msg = _get_setting_val('no_division_message', 'No division assigned to the logged-in user.')
                        return Response({'error': no_div_msg}, status=status.HTTP_400_BAD_REQUEST)
                elif role_id in district_roles:
                    if not district_val:
                        no_dist_msg = _get_setting_val('no_district_message', 'No district assigned to the logged-in user.')
                        return Response({'error': no_dist_msg}, status=status.HTTP_400_BAD_REQUEST)
                # A city admin's city is kept in 'district' until cities get their own list.
                if role_id == 'city_admin' and not district_val:
                    return Response({'error': 'Enter the city for the City Admin.'}, status=status.HTTP_400_BAD_REQUEST)

            # A Division Admin account itself is held by a DCP, an ACP or an SDPO,
            # whoever creates it (the caller checks below narrow it further).
            if role_id == 'division_admin':
                from apps.public_master.designation_matrix import DIVISION_ADMIN_DESIGNATIONS, is_division_admin_designation
                if not is_division_admin_designation(designation):
                    return Response({
                        'error': f'A Division Admin\'s designation must be one of: {", ".join(DIVISION_ADMIN_DESIGNATIONS)}.'
                    }, status=status.HTTP_400_BAD_REQUEST)

            # A Station Head is a PI, an API or a PSI, whoever creates them.
            if role_id == 'station_head':
                from apps.public_master.designation_matrix import STATION_HEAD_DESIGNATIONS, is_station_head_designation
                if not is_station_head_designation(designation):
                    return Response({
                        'error': f'A Station Head\'s designation must be one of: {", ".join(STATION_HEAD_DESIGNATIONS)}.'
                    }, status=status.HTTP_400_BAD_REQUEST)

            # A City Admin account itself is held by a CP, a Jt.CP or an Addl. CP.
            if role_id == 'city_admin':
                from apps.public_master.designation_matrix import CITY_ADMIN_DESIGNATIONS, is_city_admin_designation
                if not is_city_admin_designation(designation):
                    return Response({
                        'error': f'A City Admin\'s designation must be one of: {", ".join(CITY_ADMIN_DESIGNATIONS)}.'
                    }, status=status.HTTP_400_BAD_REQUEST)

            # Everyone a city admin onboards holds a city designation.
            elif getattr(caller, 'role_id', '') == 'city_admin':
                from apps.public_master.designation_matrix import CITY_DESIGNATIONS, is_city_designation
                if not is_city_designation(designation):
                    return Response({
                        'error': f'Under a City Admin the designation must be one of: {", ".join(CITY_DESIGNATIONS)}.'
                    }, status=status.HTTP_400_BAD_REQUEST)

            # A District Admin account itself is held by an SP or an Addl. SP.
            elif role_id == 'district_admin':
                from apps.public_master.designation_matrix import DISTRICT_ADMIN_DESIGNATIONS, is_district_admin_designation
                if not is_district_admin_designation(designation):
                    return Response({
                        'error': f'A District Admin\'s designation must be one of: {", ".join(DISTRICT_ADMIN_DESIGNATIONS)}.'
                    }, status=status.HTTP_400_BAD_REQUEST)

            # Everyone a district admin onboards holds a district designation.
            elif getattr(caller, 'role_id', '') == 'district_admin':
                from apps.public_master.designation_matrix import DISTRICT_DESIGNATIONS, is_district_designation
                if not is_district_designation(designation):
                    return Response({
                        'error': f'Under a District Admin the designation must be one of: {", ".join(DISTRICT_DESIGNATIONS)}.'
                    }, status=status.HTTP_400_BAD_REQUEST)

            # An admin creates accounts only below them and inside their own area:
            # a state admin in their state, a district or city admin in their
            # district or city, a division admin in their sub-division, a station
            # head in their station. A Master Admin may create anywhere.
            if OFFICER < caller_lvl < MASTER:
                target = SimpleNamespace(
                    uid='', role_id=role_id, station_name=station_name, station_id=station_id,
                    division_name=str(data.get('division_name') or data.get('division') or data.get('zone') or ''),
                    division_id=data.get('division_id') or '', zone=data.get('zone') or '',
                    district=district_name, district_id=district_id,
                )
                target_lvl = role_level(role_id)
                if target_lvl > caller_lvl or (target_lvl == caller_lvl and caller_lvl != STATE):
                    return Response({'error': 'You can only create accounts below your own level.'},
                                    status=status.HTTP_403_FORBIDDEN)
                caller_state = str(getattr(request, 'state_code', '') or '').upper()
                if caller_state and caller_state != state_code:
                    return Response({'error': 'You can only create accounts in your own state.'},
                                    status=status.HTTP_403_FORBIDDEN)
                if caller_lvl < STATE and not in_jurisdiction(caller, target, caller_lvl):
                    area = {DISTRICT: getattr(caller, 'district', ''),
                            DIVISION: getattr(caller, 'division_name', '') or getattr(caller, 'zone', '')}.get(
                        caller_lvl, getattr(caller, 'station_name', ''))
                    return Response({'error': f'You can only create accounts inside your own area ({area}).'},
                                    status=status.HTTP_403_FORBIDDEN)

            # A Station Head creates officers for their own station (Create
            # Officers): only the ranks below the head's own (a PI gets API, PSI
            # and the four pairs, an API gets PSI and the pairs). They approve them on that
            # page, so these accounts skip Pending Approvals.
            station_created = role_id == 'officer' and caller_lvl == STATION
            if station_created:
                from apps.public_master.designation_matrix import (
                    is_station_officer_designation, station_officer_designations)
                head_designation = getattr(caller, 'designation', '')
                if not is_station_officer_designation(designation, head_designation):
                    return Response({
                        'error': 'A Station Head can create only these ranks: '
                                 f'{", ".join(station_officer_designations(head_designation))}.'
                    }, status=status.HTTP_400_BAD_REQUEST)

            # A division is a group of two or more police stations of one
            # district or city: an admin creating a Division Admin picks them.
            division_station_list = []
            if role_id == 'division_admin':
                raw = data.get('division_stations') or data.get('stations') or []
                if isinstance(raw, str):
                    raw = raw.split(',')
                seen = set()
                for name in raw:
                    name = str(name or '').strip()
                    if name and name.casefold() not in seen:
                        seen.add(name.casefold())
                        division_station_list.append(name)
                if OFFICER < caller_lvl and len(division_station_list) < 2:
                    return Response({'error': 'Select at least two police stations for the division.'},
                                    status=status.HTTP_400_BAD_REQUEST)
                error = _check_division_stations(division_station_list, district_name,
                                                 data.get('division_name') or data.get('division') or data.get('zone') or '')
                if error:
                    return Response({'error': error}, status=status.HTTP_400_BAD_REQUEST)

            # Upstream Command Authority Validation: Block registration if jurisdiction lacks active approving admin
            if role_id not in ['master_admin', 'state_super_admin']:
                try:
                    from apps.public_master.hierarchy_availability import HierarchyAvailabilityEngine
                    is_valid, err_msg = HierarchyAvailabilityEngine.validate_posting_target(state_code, district_name, station_name)
                    if not is_valid:
                        return Response({'error': err_msg}, status=status.HTTP_400_BAD_REQUEST)
                except Exception as val_err:
                    logger.warning(f"[HierarchyValidation] Non-fatal check error: {val_err}")

            # 1. Registration for Master Admin
            if role_id == 'master_admin':
                master_user = MasterUser(
                    email=email,
                    full_name=full_name,
                    phone=phone
                )
                master_user.set_password(password)
                master_user.save()

                tokens = generate_tokens_for_user(
                    uid=str(master_user.id),
                    email=master_user.email,
                    role_id='master_admin',
                    state_code='GLOBAL',
                    user_type='master'
                )

                return Response({
                    'message': 'Master Admin registered successfully.',
                    'user': {
                        'id': str(master_user.id),
                        'email': master_user.email,
                        'full_name': master_user.full_name,
                        'role_id': 'master_admin'
                    },
                    'tokens': tokens
                }, status=status.HTTP_201_CREATED)

            # 2. Registration for State Level Users / Officers
            state_registry = StateRegistry.objects.filter(state_code=state_code).first()
            schema_name = state_registry.schema_name if state_registry else get_active_tenant_schema(request)

            # Provision schema if needed
            provision_state_schema(schema_name)
            set_tenant_schema(schema_name)

            import uuid
            uid = str(uuid.uuid4())

            # The app's admin dialog has sent a division admin's division as 'zone'.
            zone = data.get('zone') or ''
            division_name = data.get('division_name') or data.get('division') or zone
            division_id = data.get('division_id') or ''

            # Every new account waits in Pending Approvals, where any admin above
            # it in its area (the admin who created it, and those above them up
            # to the state admin) approves it. Only an account a Master Admin
            # creates (e.g. a state admin) starts active. A client-sent
            # account_status is ignored.
            initial_status = 'active' if caller_level(caller) >= MASTER else 'pending_approval'
            now_utc = datetime.now(timezone.utc)

            officer = OfficerProfile(
                uid=uid,
                email=email,
                name=full_name,
                badge_number=badge_number,
                designation=designation,
                phone=phone,
                gender=gender,
                personal_email=personal_email,
                station_name=station_name,
                station_id=station_id,
                division_name=division_name,
                division_id=division_id,
                zone=zone or None,
                additional_stations=division_station_list,
                district=district_name,
                district_id=district_id,
                role_id=role_id,
                account_status=initial_status,
                created_at=now_utc
            )
            officer.set_password(password)
            officer.save()

            # If district admin, register in District & DistrictAdmin models
            if role_id == 'district_admin' and district_name:
                # Savepoint: where the optional district tables are missing, the
                # failed query must not spoil the rest of the request.
                try:
                    with transaction.atomic():
                        dist_obj, _ = District.objects.get_or_create(
                            name=district_name,
                            defaults={'district_id': f"DST-{district_name[:4].upper()}", 'status': 'approved'}
                        )
                        DistrictAdmin.objects.update_or_create(
                            uid=uid,
                            defaults={
                                'district': dist_obj,
                                'name': full_name,
                                'email': email,
                                'phone': phone,
                                'badge_number': badge_number,
                                'status': 'active'
                            }
                        )
                except Exception as e:
                    logger.warning(f"Failed to sync DistrictAdmin record: {e}")

            # Mirror officer profile in public schema for Master Admin global visibility
            try:
                with transaction.atomic():
                    set_tenant_schema('public')
                    pub_officer = OfficerProfile(
                        uid=uid,
                        email=email,
                        name=full_name,
                        badge_number=badge_number,
                        designation=designation,
                        phone=phone,
                        gender=gender,
                        personal_email=personal_email,
                        station_name=station_name,
                        station_id=station_id,
                        division_name=division_name,
                        division_id=division_id,
                        zone=zone or None,
                        additional_stations=division_station_list,
                        district=district_name,
                        district_id=district_id,
                        role_id=role_id,
                        account_status=initial_status,
                        created_at=now_utc
                    )
                    pub_officer.set_password(password)
                    pub_officer.save()
            except Exception as e:
                logger.warning(f"Failed to mirror officer to public schema: {e}")
            finally:
                set_tenant_schema(schema_name)

            # An officer a Station Head creates waits on that Station Head's
            # Create Officers page instead of Pending Approvals.
            if station_created:
                from apps.users.models import NotificationRecord
                NotificationRecord.objects.create(
                    target_role_id='station_head',
                    target_user_uid=caller.uid,
                    target_station_name=station_name,
                    target_district=district_name,
                    target_state_code=state_code,
                    title='Officer created by Station Head',
                    body=f'Officer {full_name} ({designation}) created for {station_name}.',
                    category=STATION_CREATED,
                    registration_uid=uid,
                    status='pending'
                )

            # Dispatch Scoped Approval Notifications (RBAC + ABAC Hierarchy Routing)
            elif initial_status == 'pending_approval':
                from apps.users.models import NotificationRecord

                # 1. Target ONLY the Station Head of THIS specific station (Strict ABAC Scope)
                if station_name:
                    NotificationRecord.objects.create(
                        target_role_id='station_head',
                        target_station_name=station_name,
                        target_district=district_name,
                        target_state_code=state_code,
                        title='New Station Officer Registration Pending',
                        body=f'Officer {full_name} ({designation}) registered for {station_name}. Approval required.',
                        category='approval_request',
                        registration_uid=uid,
                        status='pending'
                    )

                # 2. Target District Admin of THIS specific district (Strict ABAC Scope)
                if district_name:
                    NotificationRecord.objects.create(
                        target_role_id='district_admin',
                        target_district=district_name,
                        target_state_code=state_code,
                        title='New District Officer Registration Pending',
                        body=f'Officer {full_name} ({designation}) registered for {station_name}, {district_name}.',
                        category='approval_request',
                        registration_uid=uid,
                        status='pending'
                    )

                # 3. Target State Super Admin of THIS state
                NotificationRecord.objects.create(
                    target_role_id='state_super_admin',
                    target_state_code=state_code,
                    title='New State Officer Registration Pending',
                    body=f'Officer {full_name} ({designation}) registered in {state_code} state.',
                    category='approval_request',
                    registration_uid=uid,
                    status='pending'
                )

                # 4. Target Master Admin
                NotificationRecord.objects.create(
                    target_role_id='master_admin',
                    title='New Officer System-Wide Registration Pending',
                    body=f'Officer {full_name} ({designation}) registered for {state_code} state.',
                    category='approval_request',
                    registration_uid=uid,
                    status='pending'
                )

            # Update UserRoleMapping in public schema
            role_obj = Role.objects.filter(id=role_id).first()
            if role_obj:
                UserRoleMapping.objects.update_or_create(
                    uid=uid,
                    defaults={
                        'email': email,
                        'role': role_obj,
                        'state': state_registry,
                        'district_id': district_id,
                        'station_id': station_id
                    }
                )

            tokens = None
            if initial_status == 'active':
                tokens = generate_tokens_for_user(
                    uid=uid,
                    email=email,
                    role_id=role_id,
                    state_code=state_code,
                    user_type='officer',
                    extra_claims={'district_id': district_id, 'station_id': station_id}
                )

            return Response({
                'message': 'Officer registered successfully.' if initial_status == 'active' else 'Registration submitted for hierarchical approval.',
                'account_status': initial_status,
                'user': {
                    'uid': uid,
                    'email': officer.email,
                    'name': officer.name,
                    'role_id': officer.role_id,
                    'state_code': state_code,
                    'district': officer.district,
                    'station_name': officer.station_name,
                    'account_status': initial_status
                },
                'tokens': tokens
            }, status=status.HTTP_201_CREATED if initial_status == 'active' else status.HTTP_202_ACCEPTED)
        except Exception as e:
            logger.error(f"[RegisterView] Unhandled exception during registration: {e}", exc_info=True)
            return Response({'error': f'Registration failed: {str(e)}'}, status=status.HTTP_400_BAD_REQUEST)


# NotificationRecord category marking an officer a Station Head created on
# the Create Officers page (target_user_uid is that Station Head)
STATION_CREATED = 'station_created'


def _station_created_uids():
    """Accounts a Station Head created: they stay out of Pending Approvals."""
    from apps.users.models import NotificationRecord
    try:
        with transaction.atomic():  # savepoint: a failed query spoils nothing else
            return set(NotificationRecord.objects.filter(category=STATION_CREATED)
                       .values_list('registration_uid', flat=True))
    except Exception as e:
        logger.warning(f"[PendingApprovals] Station-created query error: {e}")
        return set()


def _pending_account_details(off):
    """What an approver needs to see about a pending account."""
    return {
        'name': off.name or '',
        'email': off.email or '',
        'phone': off.phone or '',
        'designation': off.designation or '',
        'badge_number': off.badge_number or '',
        'target_station': off.station_name or '',
        'target_district': off.district or '',
        'division_name': off.division_name or off.zone or '',
        'additional_stations': list(off.additional_stations or []),
        'govt_id': off.govt_id or '',
        'photo_url': off.photo_url or '',
        'id_card_url': off.id_card_url or '',
        'role_id': off.role_id or 'officer',
        'account_status': off.account_status or 'pending_approval',
    }


def _add_account_details(entry, off):
    """Fill a request's empty fields from its account, keeping what it has."""
    for key, value in _pending_account_details(off).items():
        if value and not entry.get(key):
            entry[key] = value


class PendingApprovalsNotificationListView(views.APIView):
    """
    Returns pending registration notifications.
    Combines both NotificationRecord entries and pending OfficerProfiles across public & tenant schemas.
    Enforces authentication for superior officers and admins managing registration approvals.
    """
    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        from apps.users.models import NotificationRecord, OfficerProfile
        from apps.core.tenancy import set_tenant_schema

        # Officers a Station Head created are approved on its Create Officers page
        seen_uids = _station_created_uids()
        data = []
        by_uid = {}  # request per account, to add the account's details

        # A request is shown to every admin who may approve the account it is
        # for: the admin above it in its area and everyone above them.
        try:
            with transaction.atomic():  # savepoint: a failed query spoils nothing else
                pending_by_uid = {o.uid: o for o in OfficerProfile.objects.filter(
                    account_status__in=['pending_approval', 'pending'])}
        except Exception as e:
            logger.warning(f"[PendingApprovals] Pending profile query error: {e}")
            pending_by_uid = {}

        # 1. Gather pending NotificationRecord entries in active tenant schema
        try:
            with transaction.atomic():  # savepoint: a failed query spoils nothing else
                for n in NotificationRecord.objects.filter(status='pending', category='approval_request'):
                    uid = n.registration_uid
                    target = pending_by_uid.get(uid) or SimpleNamespace(
                        uid=uid, role_id='officer', station_name=n.target_station_name, district=n.target_district)
                    if uid and uid not in seen_uids and can_manage_account(request.user, target):
                        seen_uids.add(uid)
                        by_uid[uid] = {
                            'id': n.id,
                            'title': n.title,
                            'body': n.body,
                            'category': n.category,
                            'registration_uid': uid,
                            'target_station': n.target_station_name or '',
                            'target_district': n.target_district or '',
                            'created_at': n.created_at.isoformat() if hasattr(n, 'created_at') and n.created_at else datetime.now(timezone.utc).isoformat(),
                        }
                        data.append(by_uid[uid])
        except Exception as e:
            logger.warning(f"[PendingApprovals] Notif query error: {e}")

        active_schema = get_active_tenant_schema(request)

        # 2. Gather pending OfficerProfile entries in active tenant schema
        try:
            with transaction.atomic():  # savepoint: a failed query spoils nothing else
                for off in list(OfficerProfile.objects.filter(account_status__in=['pending_approval', 'pending'])):
                    if off.uid in seen_uids and off.uid not in by_uid:
                        continue
                    if off.uid in by_uid:
                        # A notification for this account: show its details too.
                        _add_account_details(by_uid[off.uid], off)
                    elif off.uid and can_manage_account(request.user, off):
                        seen_uids.add(off.uid)
                        by_uid[off.uid] = {
                            'id': f"off-{off.uid}",
                            'title': f"{off.name} ({off.designation or 'Officer'})",
                            'body': f"Pending officer registration request for {off.station_name or off.district or 'Police Station'}.",
                            'category': 'approval_request',
                            'registration_uid': off.uid,
                            **_pending_account_details(off),
                            'created_at': datetime.now(timezone.utc).isoformat(),
                        }
                        data.append(by_uid[off.uid])
        except Exception as e:
            logger.warning(f"[PendingApprovals] Tenant officer query error: {e}")

        # 3. Gather pending OfficerProfile entries in public schema
        try:
            with transaction.atomic():  # savepoint: a failed query spoils nothing else
                set_tenant_schema('public')
                for pub_off in list(OfficerProfile.objects.filter(account_status__in=['pending_approval', 'pending'])):
                    if pub_off.uid in seen_uids and pub_off.uid not in by_uid:
                        continue
                    if pub_off.uid in by_uid:
                        # A notification for this account: show its details too.
                        _add_account_details(by_uid[pub_off.uid], pub_off)
                    elif pub_off.uid and can_manage_account(request.user, pub_off):
                        seen_uids.add(pub_off.uid)
                        by_uid[pub_off.uid] = {
                            'id': f"pub-{pub_off.uid}",
                            'title': f"{pub_off.name} ({pub_off.designation or 'Officer'})",
                            'body': f"Pending officer registration request for {pub_off.station_name or pub_off.district or 'Police Station'}.",
                            'category': 'approval_request',
                            'registration_uid': pub_off.uid,
                            **_pending_account_details(pub_off),
                            'created_at': datetime.now(timezone.utc).isoformat(),
                        }
                        data.append(by_uid[pub_off.uid])
        except Exception as e:
            logger.warning(f"[PendingApprovals] Public officer query error: {e}")
        finally:
            set_tenant_schema(active_schema)

        return Response(data, status=status.HTTP_200_OK)


class StationCreatedOfficersView(views.APIView):
    """
    GET /api/auth/officers/created-by-me/: the officers the logged-in Station
    Head created on the Create Officers page, newest first, each with its
    account_status (pending_approval until approved there, then active).
    """
    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        from apps.users.models import NotificationRecord
        uid = getattr(request.user, 'uid', '')
        if not uid:
            return Response([], status=status.HTTP_200_OK)
        uids = list(NotificationRecord.objects.filter(category=STATION_CREATED, target_user_uid=uid)
                    .order_by('-created_at').values_list('registration_uid', flat=True))
        by_uid = {o.uid: o for o in OfficerProfile.objects.filter(uid__in=uids)}
        data = []
        for officer_uid in uids:
            off = by_uid.get(officer_uid)
            if off is None:
                continue
            data.append({'uid': off.uid, 'name': off.name or '', 'designation': off.designation or '',
                         'badge_number': off.badge_number or '', 'phone': off.phone or '',
                         'email': off.email or '', 'personal_email': off.personal_email or '',
                         'account_status': off.account_status or '',
                         # Where they serve and their role, for the officer details dialog
                         'role_id': off.role_id or 'officer', 'station_name': off.station_name or '',
                         'district': off.district or '',
                         'division_name': off.division_name or off.zone or ''})
        return Response(data, status=status.HTTP_200_OK)


class MyStationStaffView(views.APIView):
    """
    GET /api/auth/my-station/staff/: the active officers and staff of the
    logged-in person's own (main) station, for the My Station page. Every
    station officer may read it; it never lists another station.
    """
    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        from django.db.models.functions import Lower, Trim
        from apps.authentication.approval_scope import STATION_ROLES
        station = (getattr(request.user, 'station_name', '') or '').strip()
        if not station:
            return Response({'station_name': '', 'people': []}, status=status.HTTP_200_OK)
        rows = (OfficerProfile.objects.annotate(st=Lower(Trim('station_name')))
                .filter(st=station.lower(), account_status='active')
                .exclude(name__isnull=True).exclude(name='')
                .order_by('name')
                .values('uid', 'name', 'designation', 'role_id'))
        people = [{'uid': r['uid'], 'name': r['name'], 'designation': r['designation'] or '',
                   'is_station_head': (r['role_id'] or '').strip().lower() in STATION_ROLES}
                  for r in rows]
        return Response({'station_name': station, 'people': people}, status=status.HTTP_200_OK)


# What a Station Head may set an officer's role to from Officer Details: only
# roles below their own (station_head / station_admin are their own level).
STATION_OFFICER_ROLES = ('officer',)


def _same_station(a, b):
    return (a or '').strip().lower() == (b or '').strip().lower() != ''


def _forget_cached_login(request, uid):
    """Drop the cached profile so the next request sees the change at once."""
    schema = getattr(request, 'state_schema', None) or get_active_tenant_schema(request)
    cache.delete(f"auth_officer_profile_{schema}_{uid}")


def _save_officer(officer, fields):
    """Save the changed fields in the state schema and in the public mirror."""
    from apps.core.tenancy import TenantContext
    officer.save(update_fields=list(fields) + ['updated_at'])
    try:
        with transaction.atomic(), TenantContext('public'):
            mirror = OfficerProfile.objects.filter(uid=officer.uid).first()
            if mirror is not None:
                for f in fields:
                    setattr(mirror, f, getattr(officer, f))
                mirror.save(update_fields=list(fields) + ['updated_at'])
    except Exception as e:
        logger.warning(f"[StationOfficerManage] Public mirror not updated for {officer.uid}: {e}")


class _StationOfficerActionView(views.APIView):
    """
    Base for the Station Head's actions on Officer Details. Only the officer's
    own Station Head (station level, same station) may act, only on an
    officer below their level, and never on themselves.
    """
    permission_classes = [permissions.IsAuthenticated]

    def officer_or_error(self, request, uid):
        caller = request.user
        if caller_level(caller) != STATION:
            return None, Response({'error': 'Only a Station Head can do this.'}, status=status.HTTP_403_FORBIDDEN)
        officer = OfficerProfile.objects.filter(uid=uid).first()
        if officer is None:
            return None, Response({'error': 'Officer not found.'}, status=status.HTTP_404_NOT_FOUND)
        if (officer.uid == getattr(caller, 'uid', None) or role_level(officer.role_id) >= STATION
                or not _same_station(officer.station_name, getattr(caller, 'station_name', ''))):
            return None, Response({'error': 'You can only manage officers of your own station.'},
                                  status=status.HTTP_403_FORBIDDEN)
        return officer, None


class StationOfficerEditView(_StationOfficerActionView):
    """
    PATCH /api/auth/officers/<uid>/: change only the mobile number, personal
    email, role and rank. Anything else sent is ignored.
    """

    def patch(self, request, uid):
        from apps.public_master.designation_matrix import (
            is_station_officer_designation, station_officer_designations)
        officer, error = self.officer_or_error(request, uid)
        if error:
            return error
        data, changed, errors = request.data, [], {}

        if 'phone' in data:
            phone = ''.join(c for c in str(data.get('phone') or '') if c.isdigit())
            if len(phone) != 10:
                errors['phone'] = 'Enter a 10-digit mobile number.'
            elif (OfficerProfile.objects.filter(phone=phone).exclude(uid=officer.uid).exists()
                  or MasterUser.objects.filter(phone=phone).exists()):
                errors['phone'] = 'Another account already uses this mobile number.'
            else:
                officer.phone = phone
                changed.append('phone')

        if 'personal_email' in data:
            email = str(data.get('personal_email') or '').strip().lower()
            if email and not ('@' in email and '.' in email.split('@')[-1]):
                errors['personal_email'] = 'Enter a valid email.'
            else:
                officer.personal_email = email
                changed.append('personal_email')

        if 'role_id' in data:
            role = str(data.get('role_id') or '').strip().lower()
            if role not in STATION_OFFICER_ROLES:
                errors['role_id'] = 'A Station Head can set only these roles: ' + ', '.join(STATION_OFFICER_ROLES) + '.'
            else:
                officer.role_id = role
                changed.append('role_id')

        if 'designation' in data:
            rank = str(data.get('designation') or '').strip()
            head_rank = getattr(request.user, 'designation', '')
            if not is_station_officer_designation(rank, head_rank):
                errors['designation'] = ('A Station Head can set only these ranks: '
                                         f'{", ".join(station_officer_designations(head_rank))}.')
            else:
                officer.designation = rank.upper()
                changed.append('designation')

        if errors:
            return Response({'error': next(iter(errors.values())), 'errors': errors},
                            status=status.HTTP_400_BAD_REQUEST)
        if changed:
            _save_officer(officer, changed)
            _forget_cached_login(request, officer.uid)
        return Response({
            'uid': officer.uid, 'phone': officer.phone or '', 'personal_email': officer.personal_email or '',
            'role_id': officer.role_id or 'officer', 'designation': officer.designation or '',
        }, status=status.HTTP_200_OK)


class StationOfficerPasswordView(_StationOfficerActionView):
    """POST /api/auth/officers/<uid>/password/ {"password"}: set a new password."""

    def post(self, request, uid):
        officer, error = self.officer_or_error(request, uid)
        if error:
            return error
        password = str(request.data.get('password') or '').strip()
        if len(password) < 6:
            return Response({'error': 'The password needs at least 6 characters.'},
                            status=status.HTTP_400_BAD_REQUEST)
        officer.set_password(password)
        _save_officer(officer, ['password'])
        _forget_cached_login(request, officer.uid)
        return Response({'message': 'Password updated.'}, status=status.HTTP_200_OK)


class StationOfficerStatusView(_StationOfficerActionView):
    """
    POST /api/auth/officers/<uid>/status/ {"action": "deactivate" | "activate"}.
    A deactivated officer can't sign in, and a signed-in one is turned away
    on their next request, until the Station Head activates them again.
    """

    def post(self, request, uid):
        officer, error = self.officer_or_error(request, uid)
        if error:
            return error
        action = str(request.data.get('action') or '').strip().lower()
        if action == 'deactivate':
            if officer.account_status != 'active':
                return Response({'error': 'Only an active account can be deactivated.'},
                                status=status.HTTP_400_BAD_REQUEST)
            officer.account_status = 'inactive'
        elif action == 'activate':
            if officer.account_status != 'inactive':
                return Response({'error': 'Only a deactivated account can be activated here.'},
                                status=status.HTTP_400_BAD_REQUEST)
            officer.account_status = 'active'
        else:
            return Response({'error': 'Send action "deactivate" or "activate".'},
                            status=status.HTTP_400_BAD_REQUEST)
        _save_officer(officer, ['account_status'])
        _forget_cached_login(request, officer.uid)
        return Response({'uid': officer.uid, 'account_status': officer.account_status}, status=status.HTTP_200_OK)


class StationOfficerTransferView(_StationOfficerActionView):
    """
    POST /api/auth/officers/<uid>/transfer/ {"to_station_name", "reason"}:
    asks to move the officer to another station. The receiving station's
    head approves it on Pending Transfers; until then the officer stays here.
    """

    def post(self, request, uid):
        import uuid
        from apps.users.models import TransferRequest
        officer, error = self.officer_or_error(request, uid)
        if error:
            return error
        to_name = str(request.data.get('to_station_name') or '').strip()
        reason = str(request.data.get('reason') or '').strip()
        if not to_name:
            return Response({'error': 'Select a police station.'}, status=status.HTTP_400_BAD_REQUEST)
        if _same_station(to_name, officer.station_name):
            return Response({'error': 'The officer is already at this station.'}, status=status.HTTP_400_BAD_REQUEST)
        target = PoliceStation.objects.filter(station_name__iexact=to_name).first()
        if target is None:
            return Response({'error': 'That police station was not found.'}, status=status.HTTP_400_BAD_REQUEST)
        if TransferRequest.objects.filter(requested_by_uid=officer.uid, status='pending').exists():
            return Response({'error': 'This officer already has a transfer waiting for approval.'},
                            status=status.HTTP_400_BAD_REQUEST)
        to_district = target.district_name or (target.district.name if target.district_id else '') or ''
        state = str(getattr(request, 'state_code', '') or 'MH').upper()
        transfer = TransferRequest.objects.create(
            id=str(uuid.uuid4()), requested_by_uid=officer.uid, officer_name=officer.name or '',
            from_designation=officer.designation or '', to_designation=officer.designation or '',
            from_station_name=officer.station_name or '', to_station_name=target.station_name,
            from_district=officer.district or '', to_district=to_district,
            from_state=state, to_state=state,
            from_unit_type='Police Station', to_unit_type='Police Station',
            reason=reason, status='pending',
        )
        return Response({'id': transfer.id, 'status': transfer.status, 'to_station_name': transfer.to_station_name},
                        status=status.HTTP_201_CREATED)


class ApproveRejectOfficerRegistrationView(views.APIView):
    """
    Approve or Reject pending officer registration. Enforces strict ABAC + RBAC hierarchy authorization and dynamic DB permissions.
    """
    permission_classes = [permissions.IsAuthenticated]

    def post(self, request, uid):
        from apps.users.models import NotificationRecord
        from apps.core.tenancy import set_tenant_schema
        active_schema = get_active_tenant_schema(request)
        action = request.data.get('action', 'approve').lower()
        caller = request.user

        officer = OfficerProfile.objects.filter(uid=uid).first()
        if not officer:
            try:
                set_tenant_schema('public')
                officer = OfficerProfile.objects.filter(uid=uid).first()
            except Exception:
                pass
            finally:
                try:
                    set_tenant_schema(active_schema)
                except Exception:
                    pass

        if not officer:
            return Response({'error': 'Target officer profile not found'}, status=status.HTTP_404_NOT_FOUND)

        # RBAC (role / DB permission level) + ABAC (same unit, lower level, not self).
        # An account outside the caller's state schema is only for a Master Admin.
        in_caller_state = OfficerProfile.objects.filter(uid=uid).exists()
        if not can_manage_account(caller, officer) or (
                not in_caller_state and caller_level(caller) < MASTER):
            return Response({
                'error': f'Access Denied: You do not have permissions to approve registration requests in jurisdiction scope ({getattr(caller, "station_name", getattr(caller, "district", "N/A"))}).'
            }, status=status.HTTP_403_FORBIDDEN)

        new_status = 'active' if action == 'approve' else 'rejected'
        notif_status = 'approved' if action == 'approve' else 'rejected'

        def update_copies(schema_label):
            # One savepoint per table: a schema without a notifications table
            # must not undo the account update, nor spoil the rest of the request.
            for model, field, values in ((OfficerProfile, 'uid', {'account_status': new_status}),
                                         (NotificationRecord, 'registration_uid',
                                          {'status': notif_status, 'is_read': True})):
                try:
                    with transaction.atomic():
                        model.objects.filter(**{field: str(uid)}).update(**values)
                except Exception as ex:
                    logger.warning(f"[ApproveRegistration] {schema_label} {model.__name__} update error: {ex}")

        # 1. Update in active schema
        update_copies('Active schema')

        # 2. Update in public schema
        if active_schema != 'public':
            try:
                set_tenant_schema('public')
                update_copies('Public schema')
            finally:
                set_tenant_schema(active_schema)

        # 3. Update across all registered state tenant schemas
        try:
            with transaction.atomic():
                set_tenant_schema('public')
                state_schemas = list(StateRegistry.objects.values_list('schema_name', flat=True))
            for sch in state_schemas:
                if sch != active_schema:
                    set_tenant_schema(sch)
                    update_copies(f"Schema {sch}")
        except Exception as ex:
            logger.warning(f"[ApproveRegistration] Multi-tenant update error: {ex}")
        finally:
            set_tenant_schema(active_schema)

        if action == 'approve':
            return Response({'message': f'Officer {officer.name} account successfully APPROVED and activated.'}, status=status.HTTP_200_OK)
        else:
            return Response({'message': f'Officer {officer.name} registration REJECTED.'}, status=status.HTTP_200_OK)


LOGIN_SCHEMA_CACHE_SECONDS = 12 * 60 * 60


def _login_schema_cache_key(email):
    return f"login_schema:{email}"


class LoginView(views.APIView):
    """
    Primary Login API endpoint: POST /api/v1/auth/login/
    """
    authentication_classes = []
    permission_classes = [permissions.AllowAny]

    def post(self, request):
        email = request.data.get('email', '').strip().lower()
        password = request.data.get('password', '')
        state_code = request.data.get('state_code', 'MH').upper()

        if not email or not password:
            return Response({'error': 'Email and password are required.'}, status=status.HTTP_400_BAD_REQUEST)

        # 1. Try authenticating as Master Admin
        master_user = MasterUser.objects.filter(email=email, is_active=True).first()
        if master_user and master_user.check_password(password):
            tokens = generate_tokens_for_user(
                uid=str(master_user.id),
                email=master_user.email,
                role_id='master_admin',
                state_code='GLOBAL',
                user_type='master'
            )
            return Response({
                'message': 'Master Admin login successful.',
                'user': {
                    'id': str(master_user.id),
                    'email': master_user.email,
                    'full_name': master_user.full_name,
                    'role_id': 'master_admin'
                },
                'tokens': tokens
            }, status=status.HTTP_200_OK)

        # 2. Try authenticating as Officer / State Admin
        #
        # TENANT ISOLATION POLICY:
        # If the client explicitly declares a state_code (e.g. 'BR' for Bihar), we ONLY
        # search in that tenant's schema. We NEVER silently re-route to another state's
        # schema. Doing so would be a cross-tenant data leak (the Bihar-sees-Maharashtra
        # bug). Cross-schema fallback (Steps 2B/2C) is suppressed when state is declared.
        requested_tenant = (
            request.data.get('state_code') or
            request.data.get('tenant_id') or
            request.data.get('tenant') or
            request.headers.get('X-Tenant-Id') or
            request.headers.get('X-State-Code') or
            ''
        ).strip()

        # Resolve tenant schema from state_code or schema name
        state_registry = None
        schema_name = None
        tenant_explicitly_declared = bool(requested_tenant)
        if requested_tenant:
            state_registry = StateRegistry.objects.filter(
                state_code__iexact=requested_tenant
            ).first() or StateRegistry.objects.filter(
                schema_name__iexact=requested_tenant
            ).first()
            if state_registry:
                schema_name = state_registry.schema_name
            else:
                # Tenant declared but not found in registry — hard fail, no cross-search
                logger.warning(f"[LoginView] Declared tenant '{requested_tenant}' not found in StateRegistry")
                return Response({'error': 'Invalid email or password.'}, status=status.HTTP_401_UNAUTHORIZED)

        officer = None
        matched_state_code = state_registry.state_code if state_registry else None

        # Each password check runs PBKDF2 (1.5M rounds in Django 6.1, several
        # seconds on a small server), so verify each stored hash at most once per
        # login. The same officer mirrored in public and a state schema shares
        # the hash.
        verified_hashes = {}

        def password_ok(user):
            encoded = user.password or ''
            if encoded not in verified_hashes:
                verified_hashes[encoded] = user.check_password(password)
            return verified_hashes[encoded]

        # Schema this email last logged in from; only tried first, never trusted.
        preferred_schema = cache.get(_login_schema_cache_key(email))

        def preferred_first(states):
            return sorted(states, key=lambda st: st.schema_name != preferred_schema)

        # Step 2A: Search ONLY in the declared tenant schema (strict isolation)
        if schema_name:
            try:
                set_tenant_schema(schema_name)
                cand = OfficerProfile.objects.filter(email=email).first()
                if cand and cand.password and password_ok(cand):
                    officer = cand
            except Exception as e:
                logger.warning(f"[LoginView] Targeted schema {schema_name} query failed: {e}")

        # Step 2B: Search in public schema (only when NO explicit state_code was declared
        # OR when the officer wasn't found in the declared schema — but ONLY to find the
        # officer, NOT to assign their state_code; state_code must come from state_registry).
        # When state is explicitly declared, also allow public lookup as a mirror check,
        # but do NOT allow the public record to override matched_state_code.
        if not officer:
            try:
                set_tenant_schema('public')
                cand = OfficerProfile.objects.filter(email=email).first()
                if cand:
                    if cand.password and password_ok(cand):
                        officer = cand
                        # If tenant was declared, keep matched_state_code from state_registry.
                        # If not declared, matched_state_code remains None (resolved in Step 2D).
                    elif not cand.password and not tenant_explicitly_declared:
                        # Accept password-less public officer only if no tenant was declared
                        officer = cand
            except Exception as e:
                logger.warning(f"[LoginView] Public schema query failed: {e}")

        # Step 2C: Cross-schema search — ONLY when no explicit state was declared.
        # If the client said state_code=BR and we found nothing, return 401 immediately
        # rather than searching other states and potentially leaking cross-tenant data.
        if not officer or not password_ok(officer):
            if tenant_explicitly_declared:
                # Explicit state declared but officer not found/authenticated in that state
                logger.info(f"[LoginView] Tenant isolation: refusing cross-schema search for declared tenant '{requested_tenant}'")
                return Response({'error': 'Invalid email or password.'}, status=status.HTTP_401_UNAUTHORIZED)
            # No state declared: legacy cross-schema fallback (only for accounts without state_code)
            active_states = preferred_first(StateRegistry.objects.filter(is_active=True))
            for st in active_states:
                if schema_name and st.schema_name == schema_name:
                    continue
                try:
                    set_tenant_schema(st.schema_name)
                    cand = OfficerProfile.objects.filter(email=email).first()
                    if cand and cand.password and password_ok(cand):
                        officer = cand
                        schema_name = st.schema_name
                        matched_state_code = st.state_code
                        break
                except Exception as ex:
                    logger.warning(f"[LoginView] Multi-tenant fallback search in {st.schema_name} failed: {ex}")

        # Step 2D: Resolve state for officer found only in public mirror (no-state-declared path).
        # This code path is not reached when tenant_explicitly_declared=True (we returned above).
        if officer and not matched_state_code:
            badge = getattr(officer, 'badge_number', '') or ''
            for st in StateRegistry.objects.filter(is_active=True):
                if (f"-{st.state_code}" in badge.upper()
                        or st.state_name.lower() in (officer.district or '').lower()
                        or st.state_name.lower() in (officer.station_name or '').lower()):
                    matched_state_code = st.state_code
                    schema_name = st.schema_name
                    break

            if not matched_state_code:
                for st in preferred_first(StateRegistry.objects.filter(is_active=True)):
                    try:
                        set_tenant_schema(st.schema_name)
                        if OfficerProfile.objects.filter(uid=officer.uid).exists():
                            matched_state_code = st.state_code
                            schema_name = st.schema_name
                            break
                    except Exception:
                        pass

        if not matched_state_code:
            # No state resolved and no explicit declaration — this is a genuine public-only
            # account with no registered state. Default schema to public and log a warning
            # so this can be investigated. We do NOT silently use 'maharashtra' here.
            logger.warning(f"[LoginView] Could not resolve tenant for officer {email} — no state_code in registry")
            # Assign to public schema only (not maharashtra)
            matched_state_code = 'PUBLIC'
            schema_name = 'public'

        set_tenant_schema(schema_name)

        if officer and password_ok(officer):
            if officer.account_status == 'inactive':
                return Response({
                    'error': 'Your account is deactivated. Contact your Station Head to activate it.'
                }, status=status.HTTP_403_FORBIDDEN)
            if officer.account_status != 'active':
                return Response({
                    'error': 'Account Authorization Pending: Your registration request is currently awaiting approval from your Station Head or Superior Officer.'
                }, status=status.HTTP_403_FORBIDDEN)

            if schema_name and schema_name != 'public':
                cache.set(_login_schema_cache_key(email), schema_name, timeout=LOGIN_SCHEMA_CACHE_SECONDS)

            tokens = generate_tokens_for_user(
                uid=officer.uid,
                email=officer.email,
                role_id=officer.role_id,
                state_code=matched_state_code,
                user_type='officer',
                extra_claims={'district_id': officer.district_id, 'station_id': officer.station_id}
            )

            return Response({
                'message': 'Login successful.',
                'user': {
                    'uid': officer.uid,
                    'email': officer.email,
                    'name': officer.name,
                    'badge_number': officer.badge_number,
                    'designation': officer.designation,
                    'role_id': officer.role_id,
                    'state_code': matched_state_code,
                    'district': officer.district,
                    'station_name': officer.station_name,
                    'account_status': officer.account_status,
                    'department_logo_url': _state_logo_url(matched_state_code),
                },
                'tokens': tokens
            }, status=status.HTTP_200_OK)

        return Response({'error': 'Invalid email or password.'}, status=status.HTTP_401_UNAUTHORIZED)


from apps.core.cache_decorators import cache_response


class UserPermissionsView(views.APIView):
    """
    Dynamic Permissions Retrieval API: GET /api/v1/auth/me/permissions/
    Returns dynamic list of permission codes configured in public.role_permissions for logged-in user.
    """

    @cache_response(ttl=3600, key_prefix="user_permissions")
    def get(self, request):
        user = request.user
        role_id = getattr(user, 'role_id', None) or getattr(user, 'role', None) or 'officer'
        state_code = getattr(user, 'state_code', getattr(request, 'state_code', 'MH'))

        granted_perms = list(RolePermission.objects.filter(
            role_id=role_id,
            is_granted=True
        ).values_list('permission_id', flat=True))

        return Response({
            'role_id': role_id,
            'state_code': state_code,
            'permissions': granted_perms
        }, status=status.HTTP_200_OK)


class ChangePasswordView(views.APIView):
    """
    API endpoint to change user password in PostgreSQL database: POST /api/v1/auth/change-password/
    Updates user password across active tenant and public schemas.
    """
    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        old_password = request.data.get('old_password', '')
        new_password = request.data.get('new_password', '')

        if not old_password or not new_password:
            return Response({'error': 'Both current password and new password are required.'}, status=status.HTTP_400_BAD_REQUEST)

        if len(new_password) < 6:
            return Response({'error': 'New password must be at least 6 characters long.'}, status=status.HTTP_400_BAD_REQUEST)

        if old_password == new_password:
            return Response({'error': 'New password cannot be the same as current password.'}, status=status.HTTP_400_BAD_REQUEST)

        user = request.user
        if not user or not getattr(user, 'is_authenticated', False):
            return Response({'error': 'Authentication required.'}, status=status.HTTP_401_UNAUTHORIZED)

        # Verify old password against database
        if not user.check_password(old_password):
            return Response({'error': 'Current password is incorrect.'}, status=status.HTTP_400_BAD_REQUEST)

        # Set new hashed password in database
        user.set_password(new_password)
        user.save()

        # Sync across public schema if OfficerProfile exists in public
        active_schema = get_active_tenant_schema(request)
        if active_schema != 'public' and hasattr(user, 'uid') and user.uid:
            try:
                set_tenant_schema('public')
                pub_officer = OfficerProfile.objects.filter(uid=user.uid).first()
                if pub_officer:
                    pub_officer.set_password(new_password)
                    pub_officer.save()
            except Exception as e:
                logger.warning(f"[ChangePasswordView] Public schema sync warning: {e}")
            finally:
                set_tenant_schema(active_schema)

        return Response({'message': 'Password updated successfully in database.'}, status=status.HTTP_200_OK)


class CustomTokenRefreshView(views.APIView):
    """
    Custom JWT Token Refresh API endpoint: POST /api/v1/auth/token/refresh/
    Validates refresh token and re-issues new access_token and refresh_token.
    """
    permission_classes = [permissions.AllowAny]

    def post(self, request):
        refresh_raw = request.data.get('refresh', '') or request.data.get('refresh_token', '')
        if not refresh_raw:
            return Response({'error': 'Refresh token is required.'}, status=status.HTTP_400_BAD_REQUEST)

        try:
            payload = jwt.decode(refresh_raw, settings.SECRET_KEY, algorithms=['HS256'])
            uid = payload.get('uid') or payload.get('user_id')
            if not uid:
                return Response({'error': 'Invalid refresh token payload.'}, status=status.HTTP_400_BAD_REQUEST)

            tokens = generate_tokens_for_user(
                uid=uid,
                email=payload.get('email', ''),
                role_id=payload.get('role_id', 'officer'),
                state_code=payload.get('state_code', 'MH'),
                user_type=payload.get('user_type', 'officer')
            )
            return Response(tokens, status=status.HTTP_200_OK)
        except jwt.ExpiredSignatureError:
            return Response({'error': 'Refresh token has expired.'}, status=status.HTTP_401_UNAUTHORIZED)
        except Exception as e:
            return Response({'error': f'Invalid refresh token: {e}'}, status=status.HTTP_401_UNAUTHORIZED)


