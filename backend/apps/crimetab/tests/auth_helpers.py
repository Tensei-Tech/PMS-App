"""Login headers for tests that call case endpoints the way the app does."""
import jwt
from django.conf import settings

from apps.public_master.models import Permission, Role, RolePermission
from apps.users.models import OfficerProfile


def district_officer_headers(uid='test-district-officer', state_code='MH'):
    """
    Headers of a logged-in state-level officer, who sees every station of the
    state (a district admin now sees only their own district's stations).
    Case endpoints need a login; an X-State-Code header alone is not enough.
    Call inside the state's TenantContext so the profile lands in that schema.
    """
    role, _ = Role.objects.get_or_create(id='state_super_admin', defaults={'name': 'State Admin', 'level': 'state'})
    perm, _ = Permission.objects.get_or_create(id='state:view_all', defaults={'module': 'state'})
    RolePermission.objects.update_or_create(role=role, permission=perm, defaults={'is_granted': True})
    OfficerProfile.objects.update_or_create(uid=uid, defaults={
        'email': f'{uid}@example.com', 'name': uid, 'station_name': 'District HQ',
        'role_id': 'state_super_admin', 'account_status': 'active',
    })
    token = jwt.encode({'uid': uid, 'state_code': state_code, 'user_type': 'officer'},
                       settings.SECRET_KEY, algorithm='HS256')
    return {'HTTP_AUTHORIZATION': f'Bearer {token}', 'HTTP_X_STATE_CODE': state_code}
