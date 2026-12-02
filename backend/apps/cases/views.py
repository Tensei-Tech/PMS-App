import logging
from rest_framework import viewsets, permissions, exceptions, status
from rest_framework.views import APIView
from rest_framework.decorators import action
from rest_framework.response import Response
from rest_framework.pagination import PageNumberPagination
from django.db import connection, transaction
from django.db.models import Q
from apps.cases.group_filters import group_case_q, preventive_case_q
from apps.cases.models import CaseRecord, is_ad_case_disposed
from apps.cases.serializers import CaseRecordSerializer, CreateCaseSerializer, CaseRecordListSerializer
from apps.core.permissions import check_dynamic_permission, HasPermission
from apps.repositories import CaseRepository
from apps.core.tenancy import TenantContext, get_active_tenant_schema

logger = logging.getLogger(__name__)


# Mixin providing a default no-op _enrich_data so views that call it
# (but don't override it) won't raise AttributeError.
class EnrichMixin:
    """Default enrichment: guarantees an 'extra_fields' dict on each item."""
    def _enrich_data(self, data_list):
        for item in data_list:
            if not isinstance(item.get("extra_fields"), dict):
                item["extra_fields"] = {}

EnrichDataMixin = EnrichMixin


class StandardCasePagination(PageNumberPagination):
    page_size = 20
    page_size_query_param = 'page_size'
    max_page_size = 10000

    def paginate_queryset(self, queryset, request, view=None):
        ps = str(request.query_params.get('page_size', '')).lower()
        if ps == 'all' or str(request.query_params.get('all', '')).lower() == 'true':
            return None
        return super().paginate_queryset(queryset, request, view=view)



from apps.core.cache_decorators import cache_response
from apps.core.cache import upstash_cache


class CasePagination(PageNumberPagination):
    page_size = 25
    page_size_query_param = 'page_size'
    max_page_size = 100


def _resolve_tenant_and_validate(request):
    target_schema = getattr(request, 'state_schema', None)
    if not target_schema or target_schema == 'public':
        target_schema = get_active_tenant_schema(request)

    user = getattr(request, 'user', None)
    is_master = getattr(user, 'role_id', '') == 'master_admin' or getattr(user, 'user_type', '') == 'master'
    if not is_master and (not target_schema or target_schema == 'public'):
        user_state = getattr(user, 'state_code', None) or getattr(user, 'state_schema', None)
        if user_state and str(user_state).upper() != 'GLOBAL':
            from apps.core.middleware import _STATE_SCHEMA_CACHE
            target_schema = _STATE_SCHEMA_CACHE.get(str(user_state).upper(), str(user_state).lower())
        elif connection.vendor != 'postgresql':
            target_schema = 'public'
        else:
            return None, Response(
                {'error': 'State tenant schema is required. Please provide authentication token or X-State-Code header.'},
                status=status.HTTP_400_BAD_REQUEST
            )
    return target_schema, None


class CaseRecordViewSet(viewsets.ModelViewSet):
    """
    API endpoint for viewing, creating, updating, and filtering case records.
    Uses CaseRepository from feature repositories to encapsulate ORM access and 4-tier access checks.
    """
    queryset = CaseRecord.objects.all()
    serializer_class = CaseRecordSerializer
    pagination_class = CasePagination
    permission_classes = [permissions.IsAuthenticated]

    def get_serializer_class(self):
        if self.action == 'list':
            return CaseRecordListSerializer
        return CaseRecordSerializer

    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.case_repo = CaseRepository()

    def _get_target_schema(self, request):
        target_schema = getattr(request, 'state_schema', None)
        if not target_schema or target_schema == 'public':
            target_schema = get_active_tenant_schema(request)
        return target_schema or 'public'

    def initial(self, request, *args, **kwargs):
        super().initial(request, *args, **kwargs)
        target_schema = self._get_target_schema(request)
        user = request.user
        is_master = getattr(user, 'role_id', '') == 'master_admin' or getattr(user, 'user_type', '') == 'master'
        if connection.vendor == 'postgresql' and not is_master and (not target_schema or target_schema == 'public'):
            user_state = getattr(user, 'state_code', None)
            if not user_state:
                raise exceptions.ValidationError({'error': 'Valid state tenant schema is required to access case records.'})

    @cache_response(ttl=900, key_prefix="cases:list")
    def list(self, request, *args, **kwargs):
        target_schema = self._get_target_schema(request)
        with TenantContext(target_schema):
            return super().list(request, *args, **kwargs)

    def retrieve(self, request, *args, **kwargs):
        target_schema = self._get_target_schema(request)
        with TenantContext(target_schema):
            return super().retrieve(request, *args, **kwargs)

    def create(self, request, *args, **kwargs):
        target_schema = self._get_target_schema(request)
        with TenantContext(target_schema):
            return super().create(request, *args, **kwargs)

    def destroy(self, request, *args, **kwargs):
        target_schema = self._get_target_schema(request)
        with TenantContext(target_schema):
            return super().destroy(request, *args, **kwargs)

    def _link_case_category(self, instance):
        try:
            from apps.crimetab.models.groupings import CaseCategory, CaseCategoryLink
            from django.db.models import Q
            found_cat = None
            if instance.sub_category and instance.sub_category.strip():
                found_cat = CaseCategory.objects.filter(
                    category_name__iexact=instance.sub_category.strip()
                ).first()
            if not found_cat and instance.module_key and instance.module_key.strip():
                norm = instance.module_key.replace('_', ' ').strip()
                found_cat = CaseCategory.objects.filter(
                    Q(category_code__iexact=instance.module_key.strip()) |
                    Q(category_name__iexact=norm) |
                    Q(category_name__iexact=instance.module_key.strip())
                ).first()
            if found_cat:
                CaseCategoryLink.objects.get_or_create(
                    case=instance,
                    category=found_cat,
                    defaults={'is_primary': True}
                )
        except Exception as e:
            logger.debug(f"Failed to auto-link case category: {e}")

    def perform_create(self, serializer):
        target_schema = self._get_target_schema(self.request)
        with TenantContext(target_schema):
            user = self.request.user
            if not check_dynamic_permission(user, 'case:create'):
                raise exceptions.PermissionDenied("You do not have permission to create case records.")

            created_by = getattr(user, 'uid', getattr(user, 'id', ''))
            station_name = serializer.validated_data.get('station_name') or getattr(user, 'station_name', '')

            # Auto-assign sequence for any auto-generated fields (like Tadipar sr_no)
            extra_fields = serializer.validated_data.get('extra_fields')
            if not isinstance(extra_fields, dict):
                extra_fields = {}
            sub_cat = serializer.validated_data.get('sub_category') or ''
            mod_key = serializer.validated_data.get('module_key') or ''

            # Generic database-backed auto-numbering
            from apps.crimetab.models.groupings import CaseCategory
            from apps.crimetab.services.dynamic_form_service import auto_assign_category_sequences

            cat = None
            category_id = serializer.validated_data.get('category_id') or extra_fields.get('category_id') or extra_fields.get('targetCategoryId')
            if category_id:
                cat = CaseCategory.objects.filter(category_id=category_id, is_active=True).first()
            if not cat and (mod_key or sub_cat):
                cat = CaseCategory.objects.filter(
                    Q(category_code__iexact=mod_key) |
                    Q(category_name__iexact=sub_cat) |
                    Q(category_code__iexact=sub_cat) |
                    Q(category_name__iexact=mod_key)
                ).filter(is_active=True).first()

            if cat:
                extra_fields = auto_assign_category_sequences(cat, extra_fields, station_name=station_name)
                serializer.validated_data['extra_fields'] = extra_fields

            instance = serializer.save(
                created_by=serializer.validated_data.get('created_by') or str(created_by),
                station_name=station_name,
                extra_fields=extra_fields
            )
            self._link_case_category(instance)
            upstash_cache.delete_pattern("pms:cache:*:cases:*")

    def update(self, request, *args, **kwargs):
        # Partial update by default, inside the user's tenant schema
        target_schema = self._get_target_schema(request)
        with TenantContext(target_schema):
            partial = kwargs.pop('partial', True)
            instance = self.get_object()
            serializer = self.get_serializer(instance, data=request.data, partial=partial)
            serializer.is_valid(raise_exception=True)
            self.perform_update(serializer)

            if getattr(instance, '_prefetched_objects_cache', None):
                instance._prefetched_objects_cache = {}

            return Response(serializer.data)

    def perform_update(self, serializer):
        target_schema = self._get_target_schema(self.request)
        with TenantContext(target_schema):
            user = self.request.user
            instance = self.get_object()

            # Enforce case edit scope using Repository logic
            if not user or not getattr(user, 'is_authenticated', False) or not self.case_repo.can_officer_edit_case(user, instance):
                raise exceptions.PermissionDenied("You do not have permission to edit this case record.")

            instance = serializer.save()
            self._link_case_category(instance)
            upstash_cache.delete_pattern("pms:cache:*:cases:*")

    def perform_destroy(self, instance):
        target_schema = self._get_target_schema(self.request)
        with TenantContext(target_schema):
            user = self.request.user
            if not check_dynamic_permission(user, 'case:delete'):
                raise exceptions.PermissionDenied("Only Top Leadership and Master Admins can delete case records.")
            self.case_repo.delete(instance)
            upstash_cache.delete_pattern("pms:cache:*:cases:*")

    def get_queryset(self):
        target_schema = self._get_target_schema(self.request)
        with TenantContext(target_schema):
            user = self.request.user
            if not user or not user.is_authenticated:
                return CaseRecord.objects.none()

            # Dynamic DB Permission Check: District/State visibility vs Station visibility
            if check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all'):
                queryset = self.case_repo.get_all()
            else:
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = self.case_repo.get_cases_for_stations(stations)

        # Apply query parameter filters
        module_key = self.request.query_params.get('module_key')
        if module_key:
            from django.db.models import Q
            from apps.crimetab.models.groupings import CaseCategory
            mod_lower = module_key.lower().strip()
            if mod_lower == 'undetected':
                from apps.cases.utils import get_undetected_base_queryset
                queryset = get_undetected_base_queryset(queryset)
            elif mod_lower == 'detected':
                detected_q = (
                    Q(accused__isnull=False) &
                    ~Q(accused__exact='') &
                    ~Q(accused__iexact='unknown') &
                    ~Q(accused__iexact='अज्ञात') &
                    ~Q(accused__iexact='unidentified')
                )
                queryset = queryset.filter(detected_q).exclude(status__in=['Disposal', 'Disposed', 'Closed', 'Resolved'])
            elif mod_lower == 'absconded':
                from apps.cases.utils import get_absconded_cases
                absconded_qs = get_absconded_cases()
                queryset = queryset.filter(id__in=absconded_qs.values_list('id', flat=True))
            elif mod_lower == 'juvenile':
                from apps.cases.utils import get_cases_by_status
                juvenile_qs = get_cases_by_status('juvenile')
                queryset = queryset.filter(id__in=juvenile_qs.values_list('id', flat=True))
            elif mod_lower in ['form_1_5', 'form_iv', 'form_i_v', '1_to_5']:
                # Group 1 ("1 to 5"): built from the database categories
                q_group = group_case_q(1)
                queryset = queryset.filter(q_group).distinct()

            elif mod_lower in ['form_6', 'form_vi', 'part_6']:
                # Group 2 ("Part 6"): built from the database categories
                q_group = group_case_q(2)
                queryset = queryset.filter(q_group).distinct()

            elif mod_lower == 'preventive':
                # Standalone preventive cases + present crime tabs where preventive applies
                queryset = queryset.filter(preventive_case_q()).distinct()

            else:
                # Specific category / module
                norm_name = module_key.replace('_', ' ').strip()
                q_mod = (
                    Q(module_key__iexact=module_key) |
                    Q(sub_category__iexact=norm_name) |
                    Q(sub_category__iexact=module_key) |
                    Q(category_links__category__category_name__iexact=norm_name) |
                    Q(category_links__category__category_code__iexact=module_key)
                )
                queryset = queryset.filter(q_mod).distinct()

        status_param = self.request.query_params.get('status')
        if status_param:
            st_lower = status_param.lower()
            if st_lower in ['disposal', 'disposed', 'closed', 'resolved']:
                queryset = queryset.filter(status__in=['Disposal', 'Disposed', 'Closed', 'Resolved'])
            elif st_lower in ['pending', 'open', 'active']:
                queryset = queryset.exclude(status__in=['Disposal', 'Disposed', 'Closed', 'Resolved'])
            else:
                queryset = queryset.filter(status__iexact=status_param)

        assigned_uid = self.request.query_params.get('assigned_officer_uid')
        if assigned_uid:
            queryset = queryset.filter(assigned_officer_uid=assigned_uid)

        station_param = self.request.query_params.get('station_name')
        if station_param:
            with TenantContext(target_schema):
                from apps.crimetab.case_access import filter_by_station_param
                queryset = filter_by_station_param(queryset, station_param)

        return queryset

    @cache_response(ttl=900, key_prefix="cases:assigned_to_me")
    @action(detail=False, methods=['get'], url_path='assigned-to-me')
    def assigned_to_me(self, request):
        """Get cases assigned to the authenticated officer."""
        target_schema = self._get_target_schema(request)
        with TenantContext(target_schema):
            user = request.user
            user_uid = str(getattr(user, 'uid', getattr(user, 'id', '')))
            if not user_uid:
                return Response([])

            active_only = request.query_params.get('active_only', 'true').lower() == 'true'
            queryset = self.case_repo.get_assigned_cases_for_officer(user_uid, active_only=active_only)

            serializer = self.get_serializer(queryset, many=True)
            return Response(serializer.data)

    @action(detail=False, methods=['get'])
    def counts(self, request):
        """Action proxy for GET /api/cases/counts/"""
        return CaseCountsView.as_view()(request._request)

    def perform_create(self, serializer):
        instance = serializer.save()
        try:
            from apps.muddemal.services.auto_fetch_service import sync_single_case_properties
            sync_single_case_properties(instance)
        except Exception:
            pass

    def perform_update(self, serializer):
        instance = serializer.save()
        try:
            from apps.muddemal.services.auto_fetch_service import sync_single_case_properties
            sync_single_case_properties(instance)
        except Exception:
            pass


# ------------------------------------------------------------------------------
# Case Aggregation & Counts Views (SQL Aggregation for Supabase Egress Reduction)
# ------------------------------------------------------------------------------

class CaseCountsView(APIView):
    """
    Returns aggregated case counts computed directly in SQL (COUNT(DISTINCT id)),
    grouped overall, by groups (1 to 5, Part 6), and by tab (module_key),
    split by status (total, pending, disposal, detected).
    Cached for 60 seconds per user.
    """
    permission_classes = [permissions.IsAuthenticated]

    @cache_response(ttl=60, key_prefix="cases:counts")
    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp

        with TenantContext(target_schema):
            from django.db.models import Count, Q
            from apps.crimetab.models.groupings import CaseCategory

            user = request.user
            station_name = request.query_params.get('station_name')

            queryset = CaseRecord.objects.all()
            if station_name:
                queryset = queryset.filter(station_name__iexact=station_name)
            elif user and getattr(user, 'is_authenticated', False) and not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            from apps.cases.utils import crime_case_q
            disposal_q = Q(status__in=['Disposal', 'Disposed', 'Closed', 'Resolved'])
            pending_q = ~disposal_q & crime_case_q()
            detected_q = (
                Q(accused__isnull=False) &
                ~Q(accused__exact='') &
                ~Q(accused__iexact='unknown') &
                ~Q(accused__iexact='अज्ञात') &
                ~Q(accused__iexact='unidentified')
            ) & ~disposal_q & crime_case_q()

            # 1. Overall counts
            overall = queryset.aggregate(
                total=Count('id', distinct=True),
                pending=Count('id', filter=pending_q, distinct=True),
                disposal=Count('id', filter=disposal_q, distinct=True),
                detected=Count('id', filter=detected_q, distinct=True),
            )

            # 2. Group 1 ("1 to 5") and Group 2 ("Part 6")
            # Built from the database categories (no hard-coded module lists)
            q_g1 = group_case_q(1)
            q_g2 = group_case_q(2)

            g1 = queryset.filter(q_g1).aggregate(
                total=Count('id', distinct=True),
                pending=Count('id', filter=pending_q, distinct=True),
                disposal=Count('id', filter=disposal_q, distinct=True),
                detected=Count('id', filter=detected_q, distinct=True),
            )
            g2 = queryset.filter(q_g2).aggregate(
                total=Count('id', distinct=True),
                pending=Count('id', filter=pending_q, distinct=True),
                disposal=Count('id', filter=disposal_q, distinct=True),
                detected=Count('id', filter=detected_q, distinct=True),
            )

            # 3. Grouped by tab / module_key
            tab_rows = queryset.values('module_key').annotate(
                total=Count('id', distinct=True),
                pending=Count('id', filter=pending_q, distinct=True),
                disposal=Count('id', filter=disposal_q, distinct=True),
                detected=Count('id', filter=detected_q, distinct=True),
            )
            tabs_dict = {}
            for row in tab_rows:
                mk = row['module_key'] or 'unknown'
                tabs_dict[mk] = {
                    'total': row['total'] or 0,
                    'pending': row['pending'] or 0,
                    'disposal': row['disposal'] or 0,
                    'detected': row['detected'] or 0,
                }

            # 3b. Accurate aggregation for preventive (includes standalone + present crime tabs where preventive applies)
            try:
                prev_agg = queryset.filter(preventive_case_q()).aggregate(
                    total=Count('id', distinct=True),
                    pending=Count('id', filter=pending_q, distinct=True),
                    disposal=Count('id', filter=disposal_q, distinct=True),
                    detected=Count('id', filter=detected_q, distinct=True),
                )
                tabs_dict['preventive'] = {
                    'total': prev_agg['total'] or 0,
                    'pending': prev_agg['pending'] or 0,
                    'disposal': prev_agg['disposal'] or 0,
                    'detected': prev_agg['detected'] or 0,
                }
            except Exception as e:
                logger.debug(f"Failed to calculate preventive counts: {e}")

            g1_res = {
                'total': g1['total'] or 0,
                'pending': g1['pending'] or 0,
                'disposal': g1['disposal'] or 0,
                'detected': g1['detected'] or 0,
            }
            g2_res = {
                'total': g2['total'] or 0,
                'pending': g2['pending'] or 0,
                'disposal': g2['disposal'] or 0,
                'detected': g2['detected'] or 0,
            }

            return Response({
                'total': overall['total'] or 0,
                'total_cases': overall['total'] or 0,
                'pending': overall['pending'] or 0,
                'pending_cases': overall['pending'] or 0,
                'disposal': overall['disposal'] or 0,
                'disposed': overall['disposal'] or 0,
                'disposal_cases': overall['disposal'] or 0,
                'detected': overall['detected'] or 0,
                'detected_cases': overall['detected'] or 0,
                'groups': {
                    '1': g1_res,
                    '1_to_5': g1_res,
                    'form_1_5': g1_res,
                    '2': g2_res,
                    'part_6': g2_res,
                    'form_6': g2_res,
                },
                'tabs': tabs_dict,
                'module_counts': {k: v['total'] for k, v in tabs_dict.items()},
                'totals': {
                    'total': overall['total'] or 0,
                    'open_count': overall['pending'] or 0,
                    'pending_count': overall['pending'] or 0,
                    'resolved_count': overall['disposal'] or 0,
                    'disposal_count': overall['disposal'] or 0,
                },
            })


# ------------------------------------------------------------------------------
# Raw SQL Database Views (Secured with Dynamic RBAC, Pagination & Safe Queries)
# ------------------------------------------------------------------------------

class PendingCasesView(EnrichDataMixin, APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from apps.cases.utils import get_cases_by_status
                queryset = get_cases_by_status('pending')
            
                # Enforce station-level visibility
                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                # Apply ?io filter
                io_name = request.query_params.get('io')
                if io_name:
                    from django.db.models import Q
                    queryset = queryset.filter(
                        Q(assigned_officer__iexact=io_name) | Q(assigned_officer_uid__iexact=io_name)
                    )

                # Apply ?category / ?head filter
                category = request.query_params.get('category') or request.query_params.get('head')
                if category:
                    from django.db.models import Q
                    norm_cat = category.replace('_', ' ').strip()
                    queryset = queryset.filter(
                        Q(module_key__iexact=category) |
                        Q(sub_category__iexact=category) |
                        Q(sub_category__iexact=norm_cat) |
                        Q(category_links__category__category_name__iexact=norm_cat) |
                        Q(category_links__category__category_code__iexact=category)
                    ).distinct()

                # Apply time range filter (start_date, end_date)
                start_date = request.query_params.get('start_date')
                end_date = request.query_params.get('end_date')
                if start_date:
                    queryset = queryset.filter(created_at__date__gte=start_date)
                if end_date:
                    queryset = queryset.filter(created_at__date__lte=end_date)

                from apps.cases.serializers import CaseRecordSerializer
            
                paginator = StandardCasePagination()
                page = paginator.paginate_queryset(queryset.order_by('-created_at'), request)
                if page is not None:
                    serializer = CaseRecordSerializer(page, many=True)
                    data = serializer.data
                    self._enrich_data(data)
                    return paginator.get_paginated_response(data)
                
                serializer = CaseRecordSerializer(queryset.order_by('-created_at'), many=True)
                data = serializer.data
                self._enrich_data(data)
                return Response(data)
            except Exception as e:
                logger.exception(f"[PendingCasesView] Database error: {e}")
                return Response({'error': 'Failed to retrieve pending cases.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class IOWisePendingView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from django.db.models import Count
                from apps.cases.utils import get_cases_by_status
                queryset = get_cases_by_status('pending')
                
                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                # Apply time range filter (start_date, end_date)
                start_date = request.query_params.get('start_date')
                end_date = request.query_params.get('end_date')
                if start_date:
                    queryset = queryset.filter(created_at__date__gte=start_date)
                if end_date:
                    queryset = queryset.filter(created_at__date__lte=end_date)

                # Group by the string name if uid is missing
                counts = queryset.values('assigned_officer', 'station_name').annotate(count=Count('id')).order_by('-count')
                
                results = []
                for c in counts:
                    name = c['assigned_officer']
                    results.append({
                        'io_uid': name, # Use name as fallback uid for routing
                        'io_name': name if name else 'Unassigned',
                        'io_rank': '',
                        'station_name': c['station_name'],
                        'pending_count': c['count']
                    })

                return Response(results)
            except Exception as e:
                logger.exception(f"[IOWisePendingView] Database error: {e}")
                return Response({'error': 'Failed to retrieve IO-wise counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class TimeWisePendingView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from django.db.models import Q
                from django.utils import timezone
                from datetime import timedelta
                from apps.cases.utils import get_cases_by_status
                queryset = get_cases_by_status('pending')
                
                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                now = timezone.now()
                month_1 = now - timedelta(days=30)
                months_3 = now - timedelta(days=90)
                months_6 = now - timedelta(days=180)
                year_1 = now - timedelta(days=365)

                under_1_month = queryset.filter(created_at__gte=month_1).count()
                months_1_to_3 = queryset.filter(created_at__gte=months_3, created_at__lt=month_1).count()
                months_3_to_6 = queryset.filter(created_at__gte=months_6, created_at__lt=months_3).count()
                months_6_to_12 = queryset.filter(created_at__gte=year_1, created_at__lt=months_6).count()
                more_than_1_year = queryset.filter(created_at__lt=year_1).count()
                
                results = [
                    {'period': 'Under 1 month', 'count': under_1_month},
                    {'period': '1 to 3 months', 'count': months_1_to_3},
                    {'period': '3 to 6 months', 'count': months_3_to_6},
                    {'period': '6 to 12 months', 'count': months_6_to_12},
                    {'period': 'More than 1 year', 'count': more_than_1_year},
                    {'period': 'Under 3 months (Total)', 'count': under_1_month + months_1_to_3}
                ]

                return Response(results)
            except Exception as e:
                logger.exception(f"[TimeWisePendingView] Database error: {e}")
                return Response({'error': 'Failed to retrieve Time-wise counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class UndetectedCasesView(EnrichDataMixin, APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from apps.cases.utils import get_undetected_base_queryset
                queryset = get_undetected_base_queryset()

                # Enforce station-level visibility
                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                # Apply ?io filter
                io_name = request.query_params.get('io')
                if io_name:
                    from django.db.models import Q
                    queryset = queryset.filter(
                        Q(assigned_officer__iexact=io_name) | Q(assigned_officer_uid__iexact=io_name)
                    )

                # Apply ?category / ?head filter
                category = request.query_params.get('category') or request.query_params.get('head')
                if category:
                    norm_cat = category.replace('_', ' ').strip()
                    queryset = queryset.filter(
                        Q(module_key__iexact=category) |
                        Q(sub_category__iexact=category) |
                        Q(sub_category__iexact=norm_cat) |
                        Q(category_links__category__category_name__iexact=norm_cat) |
                        Q(category_links__category__category_code__iexact=category)
                    ).distinct()

                # Apply time range filter (start_date, end_date)
                start_date = request.query_params.get('start_date')
                end_date = request.query_params.get('end_date')
                if start_date:
                    queryset = queryset.filter(created_at__date__gte=start_date)
                if end_date:
                    queryset = queryset.filter(created_at__date__lte=end_date)

                from apps.cases.serializers import CaseRecordSerializer
                paginator = StandardCasePagination()
                page = paginator.paginate_queryset(queryset.order_by('-created_at'), request)
                if page is not None:
                    serializer = CaseRecordSerializer(page, many=True)
                    data = serializer.data
                    self._enrich_data(data)
                    return paginator.get_paginated_response(data)

                serializer = CaseRecordSerializer(queryset.order_by('-created_at'), many=True)
                data = serializer.data
                self._enrich_data(data)
                return Response(data)
            except Exception as e:
                logger.exception(f"[UndetectedCasesView] Database error: {e}")
                return Response({'error': 'Failed to retrieve undetected cases.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class UndetectedIOWiseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from django.db.models import Count
                from apps.cases.utils import get_undetected_base_queryset
                queryset = get_undetected_base_queryset()

                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                start_date = request.query_params.get('start_date')
                end_date = request.query_params.get('end_date')
                if start_date:
                    queryset = queryset.filter(created_at__date__gte=start_date)
                if end_date:
                    queryset = queryset.filter(created_at__date__lte=end_date)

                counts = queryset.values('assigned_officer', 'station_name').annotate(count=Count('id')).order_by('-count')
                results = []
                for c in counts:
                    name = c['assigned_officer']
                    results.append({
                        'io_uid': name, 
                        'io_name': name if name else 'Unassigned',
                        'io_rank': '',
                        'station_name': c['station_name'],
                        'undetected_count': c['count'],
                        'pending_count': c['count'],
                    })

                return Response(results)
            except Exception as e:
                logger.exception(f"[UndetectedIOWiseView] Database error: {e}")
                return Response({'error': 'Failed to retrieve IO-wise undetected counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class UndetectedTimeWiseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from django.utils import timezone
                from datetime import timedelta
                from apps.cases.utils import get_undetected_base_queryset
                queryset = get_undetected_base_queryset()

                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                now = timezone.now()
                month_1 = now - timedelta(days=30)
                months_3 = now - timedelta(days=90)
                months_6 = now - timedelta(days=180)
                year_1 = now - timedelta(days=365)

                under_1_month = queryset.filter(incident_date__gte=month_1).count()
                months_1_to_3 = queryset.filter(incident_date__gte=months_3, incident_date__lt=month_1).count()
                months_3_to_6 = queryset.filter(incident_date__gte=months_6, incident_date__lt=months_3).count()
                months_6_to_12 = queryset.filter(incident_date__gte=year_1, incident_date__lt=months_6).count()
                more_than_1_year = queryset.filter(incident_date__lt=year_1).count()

                results = [
                    {'period': 'Under 1 month', 'count': under_1_month},
                    {'period': '1 to 3 months', 'count': months_1_to_3},
                    {'period': '3 to 6 months', 'count': months_3_to_6},
                    {'period': '6 to 12 months', 'count': months_6_to_12},
                    {'period': 'More than 1 year', 'count': more_than_1_year},
                    {'period': 'Under 3 months (Total)', 'count': under_1_month + months_1_to_3}
                ]

                return Response(results)
            except Exception as e:
                logger.exception(f"[UndetectedTimeWiseView] Database error: {e}")
                return Response({'error': 'Failed to retrieve Time-wise undetected counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class AbscondedCasesView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        try:
            from django.db.models import Q
            from apps.cases.utils import get_absconded_cases
            queryset = get_absconded_cases()

            # Enforce station-level visibility
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            # Apply ?io filter
            io_name = request.query_params.get('io')
            if io_name:
                queryset = queryset.filter(assigned_officer=io_name)

            # Apply ?category / ?head filter
            category = request.query_params.get('category') or request.query_params.get('head')
            if category:
                norm_cat = category.replace('_', ' ').strip()
                queryset = queryset.filter(
                    Q(module_key__iexact=category) |
                    Q(sub_category__iexact=category) |
                    Q(sub_category__iexact=norm_cat) |
                    Q(category_links__category__category_name__iexact=norm_cat) |
                    Q(category_links__category__category_code__iexact=category)
                ).distinct()

            # Apply ?status filter (pending or disposal)
            status_param = request.query_params.get('status')
            if status_param:
                st_lower = status_param.lower().strip()
                if st_lower in ['disposal', 'disposed', 'closed', 'resolved']:
                    queryset = queryset.filter(status__in=['Disposal', 'Disposed', 'Closed', 'Resolved'])
                elif st_lower in ['pending', 'open', 'active']:
                    queryset = queryset.exclude(status__in=['Disposal', 'Disposed', 'Closed', 'Resolved'])

            # Apply time range filter (start_date, end_date)
            start_date = request.query_params.get('start_date')
            end_date = request.query_params.get('end_date')
            if start_date:
                queryset = queryset.filter(created_at__date__gte=start_date)
            if end_date:
                queryset = queryset.filter(created_at__date__lte=end_date)

            from apps.cases.serializers import CaseRecordSerializer
            paginator = StandardCasePagination()
            page = paginator.paginate_queryset(queryset.order_by('-created_at'), request)
            if page is not None:
                serializer = CaseRecordSerializer(page, many=True)
                return paginator.get_paginated_response(serializer.data)

            serializer = CaseRecordSerializer(queryset.order_by('-created_at'), many=True)
            return Response(serializer.data)
        except Exception as e:
            logger.exception(f"[AbscondedCasesView] Database error: {e}")
            return Response({'error': 'Failed to retrieve absconded cases.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class AbscondedIOWiseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        try:
            from django.db.models import Count
            from apps.cases.utils import get_absconded_cases
            queryset = get_absconded_cases()

            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            status_param = request.query_params.get('status')
            if status_param:
                st_lower = status_param.lower().strip()
                if st_lower in ['disposal', 'disposed', 'closed', 'resolved']:
                    queryset = queryset.filter(status__in=['Disposal', 'Disposed', 'Closed', 'Resolved'])
                elif st_lower in ['pending', 'open', 'active']:
                    queryset = queryset.exclude(status__in=['Disposal', 'Disposed', 'Closed', 'Resolved'])

            start_date = request.query_params.get('start_date')
            end_date = request.query_params.get('end_date')
            if start_date:
                queryset = queryset.filter(created_at__date__gte=start_date)
            if end_date:
                queryset = queryset.filter(created_at__date__lte=end_date)

            counts = queryset.values('assigned_officer', 'station_name').annotate(count=Count('id')).order_by('-count')
            results = []
            for c in counts:
                name = c['assigned_officer']
                results.append({
                    'io_uid': name,
                    'io_name': name if name else 'Unassigned',
                    'io_rank': '',
                    'station_name': c['station_name'],
                    'absconded_count': c['count'],
                    'pending_count': c['count'],
                })

            return Response(results)
        except Exception as e:
            logger.exception(f"[AbscondedIOWiseView] Database error: {e}")
            return Response({'error': 'Failed to retrieve IO-wise absconded counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class AbscondedTimeWiseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        try:
            from django.utils import timezone
            from datetime import timedelta
            from apps.cases.utils import get_absconded_cases
            queryset = get_absconded_cases()

            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            status_param = request.query_params.get('status')
            if status_param:
                st_lower = status_param.lower().strip()
                if st_lower in ['disposal', 'disposed', 'closed', 'resolved']:
                    queryset = queryset.filter(status__in=['Disposal', 'Disposed', 'Closed', 'Resolved'])
                elif st_lower in ['pending', 'open', 'active']:
                    queryset = queryset.exclude(status__in=['Disposal', 'Disposed', 'Closed', 'Resolved'])

            now = timezone.now()
            month_1 = now - timedelta(days=30)
            months_3 = now - timedelta(days=90)
            months_6 = now - timedelta(days=180)
            year_1 = now - timedelta(days=365)

            under_1_month = queryset.filter(incident_date__gte=month_1).count()
            months_1_to_3 = queryset.filter(incident_date__gte=months_3, incident_date__lt=month_1).count()
            months_3_to_6 = queryset.filter(incident_date__gte=months_6, incident_date__lt=months_3).count()
            months_6_to_12 = queryset.filter(incident_date__gte=year_1, incident_date__lt=months_6).count()
            more_than_1_year = queryset.filter(incident_date__lt=year_1).count()

            results = [
                {'period': 'Under 1 month', 'count': under_1_month},
                {'period': '1 to 3 months', 'count': months_1_to_3},
                {'period': '3 to 6 months', 'count': months_3_to_6},
                {'period': '6 to 12 months', 'count': months_6_to_12},
                {'period': 'More than 1 year', 'count': more_than_1_year},
                {'period': 'Under 3 months (Total)', 'count': under_1_month + months_1_to_3}
            ]
            return Response(results)
        except Exception as e:
            logger.exception(f"[AbscondedTimeWiseView] Database error: {e}")
            return Response({'error': 'Failed to retrieve time-wise absconded counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class DisposalCaseWiseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from apps.cases.utils import get_cases_by_status
                queryset = get_cases_by_status('disposal')
                
                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                io_uid = request.query_params.get('io_uid')
                if io_uid:
                    queryset = queryset.filter(assigned_officer_uid=io_uid)

                group_id = request.query_params.get('group_id')
                if group_id:
                    try:
                        from apps.cases.group_filters import group_case_q
                        queryset = queryset.filter(group_case_q(int(group_id)))
                    except Exception:
                        pass

                from django.db.models.fields.json import KeyTextTransform
                start_date = request.query_params.get('start_date') or request.query_params.get('from_date')
                end_date = request.query_params.get('end_date') or request.query_params.get('to_date')
                
                if start_date or end_date:
                    # Exclude cases with no disposal_date or empty disposal_date
                    queryset = queryset.exclude(extra_fields__disposal_date__isnull=True)
                    queryset = queryset.exclude(extra_fields__disposal_date__exact='')
                if start_date:
                    queryset = queryset.filter(extra_fields__disposal_date__gte=start_date)
                if end_date:
                    queryset = queryset.filter(extra_fields__disposal_date__lte=end_date)
                    
                district = request.query_params.get('district')
                if district:
                    from apps.public_master.models import District, PoliceStation
                    try:
                        d = District.objects.get(name__iexact=district)
                        stations_in_district = PoliceStation.objects.filter(district=d).values_list('name', flat=True)
                        queryset = queryset.filter(station_name__in=stations_in_district)
                    except District.DoesNotExist:
                        queryset = queryset.none()

                station = request.query_params.get('station')
                if station:
                    queryset = queryset.filter(station_name=station)
                    
                crime_type = request.query_params.get('crime_type')
                if crime_type:
                    from django.db.models import Q
                    queryset = queryset.filter(Q(module_key__iexact=crime_type) | Q(sub_category__iexact=crime_type))
                    
                search = request.query_params.get('search')
                if search:
                    queryset = queryset.filter(case_number__icontains=search)

                from apps.cases.serializers import DisposalCaseRecordSerializer
                from django.db.models.fields.json import KeyTextTransform
                
                # Order by module_key (grouping), then disposal_date (descending), then created_at, then id
                queryset = queryset.annotate(parsed_disposal_date=KeyTextTransform('disposal_date', 'extra_fields')).order_by('module_key', '-parsed_disposal_date', '-created_at', 'id')
                
                from apps.crimetab.models.groupings import CaseCategory
                cats = CaseCategory.objects.all()
                cat_map = {}
                for c in cats:
                    if c.category_code:
                        cat_map[c.category_code.lower()] = c.category_name
                    if c.category_name:
                        cat_map[c.category_name.lower()] = c.category_name

                paginator = StandardCasePagination()
                page = paginator.paginate_queryset(queryset, request)
                if page is not None:
                    serializer = DisposalCaseRecordSerializer(page, many=True, context={'cat_map': cat_map})
                    results = serializer.data
                    page_number = paginator.page.number
                    page_size = paginator.page.paginator.per_page
                    for idx, row in enumerate(results):
                        row['sr_no'] = (page_number - 1) * page_size + idx + 1
                    return paginator.get_paginated_response(results)
                    
                serializer = DisposalCaseRecordSerializer(queryset, many=True, context={'cat_map': cat_map})
                results = serializer.data
                for idx, row in enumerate(results):
                    row['sr_no'] = idx + 1
                return Response(results)
            except Exception as e:
                logger.exception(f"[DisposalCaseWiseView] Database error: {e}")
                return Response({'error': 'Failed to retrieve disposal cases.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class TimeWiseDisposalView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from django.db.models.fields.json import KeyTextTransform
                from apps.cases.utils import get_cases_by_status
                queryset = get_cases_by_status('disposal')
                
                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                district = request.query_params.get('district')
                if district:
                    from apps.stations.models import PoliceStation
                    stations = PoliceStation.objects.filter(district__name__iexact=district).values_list('station_name', flat=True)
                    queryset = queryset.filter(station_name__in=stations)

                group_id = request.query_params.get('group_id')
                if group_id:
                    try:
                        from apps.cases.group_filters import group_case_q
                        queryset = queryset.filter(group_case_q(int(group_id)))
                    except Exception:
                        pass

                from django.db.models.fields.json import KeyTextTransform
                from django.utils import timezone
                from datetime import timedelta, datetime
                
                now_dt = timezone.now().date()
                month_1 = now_dt - timedelta(days=30)
                months_3 = now_dt - timedelta(days=90)
                months_6 = now_dt - timedelta(days=180)
                year_1 = now_dt - timedelta(days=365)

                under_1_month = 0
                months_1_to_3 = 0
                months_3_to_6 = 0
                months_6_to_12 = 0
                more_than_1_year = 0

                cases = queryset.annotate(d_date=KeyTextTransform('disposal_date', 'extra_fields')).values_list('d_date', flat=True)
                
                import re
                for d in cases:
                    if d and isinstance(d, str):
                        d = d.strip()
                        if re.match(r'^\d{4}-\d{2}-\d{2}', d):
                            try:
                                dt = datetime.strptime(d[:10], "%Y-%m-%d").date()
                                if dt >= month_1:
                                    under_1_month += 1
                                elif dt >= months_3:
                                    months_1_to_3 += 1
                                elif dt >= months_6:
                                    months_3_to_6 += 1
                                elif dt >= year_1:
                                    months_6_to_12 += 1
                                else:
                                    more_than_1_year += 1
                            except ValueError:
                                pass
                                
                results = [
                    {'period': 'Under 1 month', 'count': under_1_month, 'start_date': month_1.strftime('%Y-%m-%d'), 'end_date': now_dt.strftime('%Y-%m-%d')},
                    {'period': '1 to 3 months', 'count': months_1_to_3, 'start_date': months_3.strftime('%Y-%m-%d'), 'end_date': month_1.strftime('%Y-%m-%d')},
                    {'period': '3 to 6 months', 'count': months_3_to_6, 'start_date': months_6.strftime('%Y-%m-%d'), 'end_date': months_3.strftime('%Y-%m-%d')},
                    {'period': '6 to 12 months', 'count': months_6_to_12, 'start_date': year_1.strftime('%Y-%m-%d'), 'end_date': months_6.strftime('%Y-%m-%d')},
                    {'period': 'More than 1 year', 'count': more_than_1_year, 'start_date': '', 'end_date': year_1.strftime('%Y-%m-%d')},
                    {'period': 'Under 3 months (Total)', 'count': under_1_month + months_1_to_3, 'start_date': months_3.strftime('%Y-%m-%d'), 'end_date': now_dt.strftime('%Y-%m-%d')}
                ]
                results = [r for r in results if r['count'] > 0]
                
                return Response(results)
            except Exception as e:
                logger.exception(f"[TimeWiseDisposalView] Database error: {e}")
                return Response({'error': 'Failed to retrieve Time-wise disposal.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class DesignationWiseDisposalView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from django.db.models import Count
                from apps.cases.utils import get_cases_by_status
                queryset = get_cases_by_status('disposal')
                
                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                district = request.query_params.get('district')
                if district:
                    from apps.stations.models import PoliceStation
                    stations = PoliceStation.objects.filter(district__name__iexact=district).values_list('station_name', flat=True)
                    queryset = queryset.filter(station_name__in=stations)

                group_id = request.query_params.get('group_id')
                if group_id:
                    try:
                        from apps.cases.group_filters import group_case_q
                        queryset = queryset.filter(group_case_q(int(group_id)))
                    except Exception:
                        pass

                counts = queryset.values('assigned_officer_uid', 'assigned_officer', 'station_name').annotate(count=Count('id')).order_by('-count')
                
                from apps.users.models import OfficerProfile
                uid_to_rank = {p.uid: p.designation for p in OfficerProfile.objects.filter(uid__in=[c['assigned_officer_uid'] for c in counts if c['assigned_officer_uid']])}
                
                results = []
                for c in counts:
                    uid = c.get('assigned_officer_uid') or ''
                    name = c.get('assigned_officer') or 'Unassigned'
                    rank = uid_to_rank.get(uid, '') if uid else ''
                    results.append({
                        'io_uid': uid,
                        'io_name': name,
                        'io_rank': rank,
                        'station_name': c['station_name'],
                        'disposal_count': c['count']
                    })
                return Response(results)
            except Exception as e:
                logger.exception(f"[DesignationWiseDisposalView] Database error: {e}")
                return Response({'error': 'Failed to retrieve IO-wise counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class DisposalCrimeTypeWiseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from django.db.models import Count
                from apps.cases.utils import get_cases_by_status
                queryset = get_cases_by_status('disposal')
                
                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                group_id = request.query_params.get('group_id')
                if group_id:
                    try:
                        from apps.cases.group_filters import group_case_q
                        queryset = queryset.filter(group_case_q(int(group_id)))
                    except Exception:
                        pass

                counts = queryset.values('module_key', 'sub_category').annotate(count=Count('id'))
                
                from apps.crimetab.models.groupings import CaseCategory
                cats = CaseCategory.objects.all()
                cat_map = {}
                for c in cats:
                    name = c.category_name if c.category_name else c.category_code
                    cat_map[c.category_code.lower()] = name
                    cat_map[name.lower()] = name

                grouped = {}
                for c in counts:
                    mk = (c.get('module_key') or '').strip()
                    sc = (c.get('sub_category') or '').strip()
                    
                    # Prioritize sub_category if present
                    raw_key = sc if sc else mk
                    if not raw_key:
                        raw_key = 'Other'
                        
                    # Try to map, otherwise use raw_key
                    display_name = cat_map.get(raw_key.lower(), raw_key.title() if sc else raw_key)
                    
                    if raw_key not in grouped:
                        grouped[raw_key] = {
                            'crime_type': raw_key,
                            'crime_type_name': display_name,
                            'count': 0
                        }
                    grouped[raw_key]['count'] += c['count']

                results = sorted(grouped.values(), key=lambda x: x['count'], reverse=True)
                return Response(results)
            except Exception as e:
                logger.exception(f"[DisposalCrimeTypeWiseView] Database error: {e}")
                return Response({'error': 'Failed to retrieve Crime-wise counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class DisposalRemindIOView(APIView):
    """
    Action endpoint to send a formal reminder to the assigned Investigating Officer (IO)
    for a case in Disposal whose CC/ST Number has not been entered.
    Creates a NotificationRecord and AuditLog entry.
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def post(self, request, pk, *args, **kwargs):
        user = request.user
        try:
            from apps.cases.models import CaseRecord
            from apps.users.models import NotificationRecord
            from apps.core.models import AuditLog
            from apps.core.tenancy import get_active_tenant_schema, set_tenant_schema

            schema = getattr(request, 'state_schema', None) or get_active_tenant_schema(request)
            if not schema:
                schema = getattr(user, 'state_schema', None)
            if schema and schema != 'public':
                set_tenant_schema(schema)

            case = CaseRecord.objects.get(pk=pk)

            target_uid = case.assigned_officer_uid
            officer_name = case.assigned_officer or 'Investigating Officer'

            title = f"Action Required: CC/ST No. Pending for Case {case.case_number}"
            body = (
                f"Please update the Court Disposal CC/ST Number for case {case.case_number} "
                f"registered at {case.station_name}."
            )

            # Create notification for IO
            NotificationRecord.objects.create(
                target_user_uid=target_uid or '',
                target_station_name=case.station_name,
                title=title,
                body=body,
                category='reminder',
                registration_uid=str(case.case_number),
                status='pending'
            )

            # Audit trail
            try:
                AuditLog.objects.create(
                    event='disposal_reminder_sent',
                    category='case',
                    uid=request.user.pk,
                    user_name=getattr(request.user, 'name', ''),
                    user_role=getattr(request.user, 'role', ''),
                    station_name=getattr(request.user, 'station_name', ''),
                    action_details=f"Disposal CC/ST No. reminder sent to IO {officer_name} for case {case.case_number}",
                    metadata={'case_id': str(case.pk), 'assigned_officer_uid': target_uid}
                )
            except Exception as ae:
                logger.warning(f"[DisposalRemindIOView] AuditLog creation skipped: {ae}")

            return Response({
                'status': 'success',
                'message': f"Reminder sent to IO {officer_name} for case {case.case_number}.",
                'case_id': str(case.pk),
                'case_number': case.case_number,
                'io_name': officer_name,
                'io_uid': target_uid,
            }, status=status.HTTP_200_OK)

        except CaseRecord.DoesNotExist:
            return Response({'error': 'Case not found.'}, status=status.HTTP_404_NOT_FOUND)
        except Exception as e:
            logger.exception(f"[DisposalRemindIOView] Error sending reminder: {e}")
            return Response(
                {'error': 'Failed to send reminder to IO.'},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )


# Reminders sent to an officer from case lists ("Remind to IO" on Disposal,
# NAFIS reminders, ...) are stored with this category.
CASE_REMINDER_CATEGORY = 'reminder'
# A case reminder stays in the IO's inbox this long, or until its action is done.
CASE_REMINDER_SHOW_DAYS = 7

_CHARGE_SHEET_KEYS = ('charge_sheet_number', 'charge_sheet_no', 'chargeSheetNumber', 'chargeSheetNo')


def _has_value(extra, keys):
    return any(str(extra.get(k) or '').strip() for k in keys)


def _reminder_action_done(title, case):
    """True when the action a reminder asks for is already saved on the case.
    Reminders with no known check (manual ones) just expire."""
    from apps.cases.constants import CC_ST_KEYS
    extra = case.extra_fields if isinstance(case.extra_fields, dict) else {}
    t = (title or '').lower()
    try:
        if 'cc/st' in t:
            return _has_value(extra, CC_ST_KEYS)
        if 'charge sheet pending' in t:
            return _has_value(extra, _CHARGE_SHEET_KEYS)
        if 'nafis pending' in t:
            from apps.crimetab.models.common_form import CaseForensics
            return not _nafis_pending_reasons(extra, CaseForensics.objects.filter(case_id=case.id).first())
        if 'dar form pending' in t:
            from apps.cases.dar_service import RoadAccidentDarService
            return bool(RoadAccidentDarService.evaluate_case_dar(case).get('is_filled'))
        if 'irad form pending' in t:
            from apps.cases.irad_service import RoadAccidentIradService
            return bool(RoadAccidentIradService.evaluate_case_irad(case).get('is_filled'))
    except Exception as e:  # a broken check must not hide or break the inbox
        logger.warning(f"[case reminders] action check failed for case {case.pk}: {e}")
    return False


def _reminder_focus_fields(title):
    """Form field keys (then label words) the reminder asks the IO to fill,
    so the app can open the case form at that field. [] for manual ones."""
    from apps.cases.constants import CC_ST_KEYS
    t = (title or '').lower()
    if 'cc/st' in t:
        return list(CC_ST_KEYS) + ['CC/ST']
    if 'charge sheet pending' in t:
        return list(_CHARGE_SHEET_KEYS) + ['Charge Sheet']
    if 'nafis pending' in t:
        return ['fingerprint_taken', 'nafis_fingerprint', 'fingerprintVal',
                'nafisFingerprint', 'Fingerprint', 'NAFIS']
    if 'dar form pending' in t:
        return ['acc_dar', 'dar_date', 'acc_dar_date', 'DAR']
    if 'irad form pending' in t:
        return ['acc_irad', 'irad_date', 'acc_irad_date', 'iRAD']
    return []


def _active_case_reminders(uid):
    """Case reminders of the officer from the last CASE_REMINDER_SHOW_DAYS days
    whose action is not yet done (newest first), with days left. Run inside the
    tenant context."""
    import datetime as _dt
    from django.utils import timezone
    from apps.users.models import NotificationRecord
    now = timezone.now()
    rows = list(NotificationRecord.objects.filter(
        category=CASE_REMINDER_CATEGORY, target_user_uid=uid,
        created_at__gte=now - _dt.timedelta(days=CASE_REMINDER_SHOW_DAYS),
    ).order_by('-created_at')[:100])

    numbers = {r.registration_uid for r in rows if r.registration_uid}
    cases = {}
    for c in CaseRecord.objects.filter(case_number__in=numbers):
        cases.setdefault((c.case_number, (c.station_name or '').strip().lower()), c)
        cases.setdefault((c.case_number, None), c)

    active = []
    for r in rows:
        case = (cases.get((r.registration_uid, (r.target_station_name or '').strip().lower()))
                or cases.get((r.registration_uid, None)))
        if case is not None and _reminder_action_done(r.title, case):
            continue
        age = (now - r.created_at).days if r.created_at else 0
        active.append((r, max(CASE_REMINDER_SHOW_DAYS - age, 1), case))
    return active[:50]


# Broadcasts from the Dispatch Broadcast / Alert dialog: one row per
# broadcast, scoped by the sender's level (see _broadcast_scope).
BROADCAST_CATEGORIES = {'Alert': 'broadcast_alert', 'Reminder': 'broadcast_reminder'}
BROADCAST_SHOW_DAYS = 7
_DIVISION_PREFIX = 'division:'


def _broadcast_scope(user):
    """(label, fields for NotificationRecord) of the area the user broadcasts to."""
    from apps.authentication.approval_scope import role_level, STATE, DISTRICT, DIVISION
    level = role_level(getattr(user, 'role_id', ''))
    district = str(getattr(user, 'district', '') or '').strip()
    division = str(getattr(user, 'division_name', '') or '').strip()
    station = str(getattr(user, 'station_name', '') or '').strip()
    if level >= STATE or getattr(user, 'is_superuser', False):
        return 'State-wide', {}
    if level == DISTRICT and district:
        return 'District-wide', {'target_district': district}
    if level == DIVISION and division:
        return 'Division-wide', {'target_role_id': f'{_DIVISION_PREFIX}{division}'}
    if station:
        return 'Station', {'target_station_name': station}
    return None, None


def _broadcasts_for(user):
    """Q of the recent broadcasts that reach this user's area."""
    import datetime as _dt
    from django.db.models import Q
    from django.utils import timezone
    uid = str(getattr(user, 'uid', '') or '').strip()
    district = str(getattr(user, 'district', '') or '').strip()
    division = str(getattr(user, 'division_name', '') or '').strip()
    stations = [getattr(user, 'station_name', '')] + list(getattr(user, 'additional_stations', None) or [])
    stations = [x.strip() for x in stations if isinstance(x, str) and x.strip()]

    def empty(f):
        return Q(**{f'{f}__isnull': True}) | Q(**{f: ''})

    reach = empty('target_district') & empty('target_station_name') & empty('target_role_id')  # state-wide
    if district:
        reach |= Q(target_district__iexact=district)
    if division:
        reach |= Q(target_role_id__iexact=f'{_DIVISION_PREFIX}{division}')
    for st in stations:
        reach |= Q(target_station_name__iexact=st)
    since = timezone.now() - _dt.timedelta(days=BROADCAST_SHOW_DAYS)
    q = Q(category__in=list(BROADCAST_CATEGORIES.values()), created_at__gte=since) & reach
    return q & ~Q(registration_uid=uid) if uid else q


class SendBroadcastView(APIView):
    """
    POST /api/cases/broadcasts/send/ - Dispatch Broadcast / Alert dialog.
    Body: type ('Alert' or 'Reminder'), message. Reaches every officer in the
    sender's state / district / division / station (by the sender's role).
    """
    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        from apps.users.models import NotificationRecord
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        user = request.user
        kind = str(request.data.get('type') or '').strip().capitalize()
        message = str(request.data.get('message') or '').strip()
        if kind not in BROADCAST_CATEGORIES:
            return Response({'error': "type must be 'Alert' or 'Reminder'."}, status=status.HTTP_400_BAD_REQUEST)
        if not message:
            return Response({'error': 'message is required.'}, status=status.HTTP_400_BAD_REQUEST)
        if len(message) > 2000:
            return Response({'error': 'message is too long (2000 characters max).'}, status=status.HTTP_400_BAD_REQUEST)

        is_master = getattr(user, 'role_id', '') == 'master_admin' or getattr(user, 'user_type', '') == 'master'
        needed = ('alert:send',) if kind == 'Alert' else ('reminder:send', 'alert:send')
        if not (is_master or any(check_dynamic_permission(user, p) for p in needed)):
            return Response({'error': f'You are not allowed to send a broadcast {kind.lower()}.'},
                            status=status.HTTP_403_FORBIDDEN)

        scope_label, scope = _broadcast_scope(user)
        if scope is None:
            return Response({'error': 'Your account has no station, division or district to broadcast to.'},
                            status=status.HTTP_400_BAD_REQUEST)

        sender = getattr(user, 'name', '') or 'Senior officer'
        designation = getattr(user, 'designation', '') or ''
        sender_label = f"{sender} ({designation})" if designation else sender
        with TenantContext(target_schema):
            rec = NotificationRecord.objects.create(
                title=f"{scope_label} {kind} from {sender_label}",
                body=message,
                category=BROADCAST_CATEGORIES[kind],
                registration_uid=str(getattr(user, 'uid', '') or ''),  # sender, to skip own broadcasts
                status='sent',
                **scope,
            )
        return Response({'status': 'success', 'id': rec.id, 'scope': scope_label}, status=status.HTTP_201_CREATED)


class MyCaseRemindersView(APIView):
    """
    GET /api/cases/reminders/inbox/ - unread case reminders addressed to the
    logged-in officer (newest first), shaped like the RTI reminders list.
    """
    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        from apps.users.models import NotificationRecord
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        uid = str(getattr(request.user, 'uid', '') or '').strip()
        results = []
        if uid:
            with TenantContext(target_schema):
                rows = _active_case_reminders(uid)
                broadcasts = list(NotificationRecord.objects.filter(
                    _broadcasts_for(request.user)).order_by('-created_at')[:50])
            for n in broadcasts:
                results.append({
                    'id': f'broadcast-{n.id}', 'kind': 'broadcast', 'title': n.title, 'message': n.body,
                    'case_number': '', 'days_left': None,
                    'created_at': n.created_at.isoformat() if n.created_at else '',
                })
            for n, days_left, case in rows:
                results.append({
                    'id': f'case-{n.id}', 'kind': 'manual', 'title': n.title, 'message': n.body,
                    'case_number': n.registration_uid or '', 'days_left': days_left,
                    # Lets the app open the case when the reminder is tapped
                    'case_id': str(case.pk) if case is not None else '',
                    'focus_fields': _reminder_focus_fields(n.title),
                    'created_at': n.created_at.isoformat() if n.created_at else '',
                })
        return Response({'count': len(results), 'results': results})


class SendCaseReminderView(APIView):
    """
    POST /api/cases/reminders/send/ - a senior sends a supervisory reminder
    (e.g. "Charge Sheet Due") to the IO of a case. Saved like "Remind to IO",
    so it shows in the IO's case reminders.

    Body: case_id, reminder_type, notes; case_number, station_name, io_uid and
    io_name are used only when case_id is not a case record.
    """
    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        from apps.users.models import NotificationRecord
        from apps.crimetab.case_access import can_access_station
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp

        data = request.data or {}
        clean = lambda k: str(data.get(k) or '').strip()
        case_id, reminder_type, notes = clean('case_id'), clean('reminder_type'), clean('notes')
        case_number, station, io_uid, io_name = (
            clean('case_number'), clean('station_name'), clean('io_uid'), clean('io_name'))
        if not reminder_type:
            return Response({'error': 'reminder_type is required.'}, status=status.HTTP_400_BAD_REQUEST)

        user = request.user
        with TenantContext(target_schema):
            case = CaseRecord.objects.filter(pk=case_id).first() if case_id.isdigit() else None
            if case is not None:
                case_number = case.case_number or case_number
                station = case.station_name or station
                io_uid = str(case.assigned_officer_uid or '').strip() or io_uid
                io_name = case.assigned_officer or io_name

            if not io_uid:
                return Response({'error': 'This case has no assigned IO to remind.'},
                                status=status.HTTP_400_BAD_REQUEST)
            if station and not can_access_station(user, station):
                return Response({'error': 'You cannot send reminders for this station.'},
                                status=status.HTTP_403_FORBIDDEN)

            sender = getattr(user, 'name', '') or 'Senior officer'
            designation = getattr(user, 'designation', '') or ''
            sender_label = f"{sender} ({designation})" if designation else sender
            body = f"Reminder from {sender_label} for case {case_number or case_id}"
            body += f" registered at {station}." if station else "."
            if notes:
                body += f" Note: {notes}"
            NotificationRecord.objects.create(
                target_user_uid=io_uid,
                target_station_name=station,
                title=f"{reminder_type}: Case {case_number or case_id}",
                body=body,
                category=CASE_REMINDER_CATEGORY,
                registration_uid=case_number or case_id,
                status='pending',
            )
        return Response({'status': 'success', 'io_uid': io_uid, 'io_name': io_name,
                         'case_number': case_number}, status=status.HTTP_201_CREATED)


class MyCaseRemindersSeenView(APIView):
    """POST /api/cases/reminders/seen/ - mark the officer's case reminders as read."""
    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        from apps.users.models import NotificationRecord
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        uid = str(getattr(request.user, 'uid', '') or '').strip()
        updated = 0
        if uid:
            with TenantContext(target_schema):
                updated = NotificationRecord.objects.filter(
                    category=CASE_REMINDER_CATEGORY, target_user_uid=uid, is_read=False,
                ).update(is_read=True)
        return Response({'updated': updated})


class CasesByCrimeTypeView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request, crime_type):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                db_table = CaseRecord._meta.db_table
                rows = []
                with connection.cursor() as cursor:
                    cursor.execute(
                        "SELECT id FROM crime_type_master WHERE crime_type = %s",
                        [crime_type]
                    )
                    master_ids = [row[0] for row in cursor.fetchall()]

                if not master_ids:
                    paginator = PageNumberPagination()
                    page = paginator.paginate_queryset([], request)
                    if page is not None:
                        return paginator.get_paginated_response(page)
                    return Response([])

                with connection.cursor() as cursor:
                    placeholders = ','.join(['%s'] * len(master_ids))

                    # Check if legacy 'cases' table exists
                    has_cases_table = False
                    if connection.vendor == 'postgresql':
                        cursor.execute("SELECT to_regclass('cases');")
                        has_cases_table = cursor.fetchone()[0] is not None
                    else:
                        cursor.execute("SELECT name FROM sqlite_master WHERE type='table' AND name='cases';")
                        has_cases_table = cursor.fetchone() is not None

                    if has_cases_table:
                        cursor.execute(f"""
                        SELECT c.case_id, c.case_number, c.title, c.status, c.priority,
                               m.crime_type, m.act, m.section, m.sub_section, m.ipc_number
                        FROM cases c
                        JOIN crime_type_master m ON m.id = c.crime_type_master_id
                            WHERE m.id IN ({placeholders})
                            ORDER BY c.created_at DESC
                        """, master_ids)
                        columns = [col[0] for col in cursor.description]
                        rows.extend([dict(zip(columns, row)) for row in cursor.fetchall()])

                    # Query CaseRecord table (cases_caserecord)
                    # Cast m.id to text to match JSON string extraction from extra_fields
                    cursor.execute(f"""
                        SELECT c.id AS case_id, c.case_number, c.title, c.status, c.priority,
                               m.crime_type, m.act, m.section, m.sub_section, m.ipc_number
                        FROM "{db_table}" c
                        JOIN crime_type_master m ON CAST(m.id AS TEXT) = (c.extra_fields ->> 'crime_type_master_id')
                        WHERE m.id IN ({placeholders})
                        ORDER BY c.created_at DESC
                    """, master_ids)
                    columns = [col[0] for col in cursor.description]
                    existing_numbers = {r.get('case_number') for r in rows}
                    for row in cursor.fetchall():
                        item = dict(zip(columns, row))
                        if item.get('case_number') not in existing_numbers:
                            rows.append(item)
                            existing_numbers.add(item.get('case_number'))

                paginator = PageNumberPagination()
                page = paginator.paginate_queryset(rows, request)
                if page is not None:
                    return paginator.get_paginated_response(page)
                return Response(rows)
            except Exception as e:
                logger.exception(f"[CasesByCrimeTypeView] Database error: {e}")
                return Response({'error': 'Failed to retrieve cases by crime type.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class CrimeTypeListView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                with connection.cursor() as cursor:
                    cursor.execute("SELECT DISTINCT crime_type FROM crime_type_master WHERE crime_type IS NOT NULL AND crime_type != '' ORDER BY crime_type")
                    rows = cursor.fetchall()
                return Response([r[0] for r in rows if r[0]])
            except Exception as e:
                logger.exception(f"[CrimeTypeListView] Database error: {e}")
                return Response({'error': 'Failed to retrieve crime types.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class SectionsByCrimeTypeView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request, crime_type):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                with connection.cursor() as cursor:
                    cursor.execute("""
                        SELECT id, act, section, sub_section, ipc_number
                        FROM crime_type_master
                        WHERE crime_type = %s
                        ORDER BY section, sub_section
                    """, [crime_type])
                    columns = [col[0] for col in cursor.description]
                    rows = [dict(zip(columns, row)) for row in cursor.fetchall()]
                return Response(rows)
            except Exception as e:
                logger.exception(f"[SectionsByCrimeTypeView] Database error: {e}")
                return Response({'error': 'Failed to retrieve sections.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class CreateCaseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:create')]

    def post(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp

        serializer = CreateCaseSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        validated = serializer.validated_data

        with TenantContext(target_schema):
            try:
                # Use Django ORM instead of raw INSERT ... RETURNING (Postgres-only)
                case = CaseRecord.objects.create(
                    case_number=validated['case_number'],
                    title=validated['title'],
                    module_key=validated['module'],
                    priority=validated.get('priority', 'Low'),
                    status=validated.get('status', 'Draft'),
                    description=validated.get('description', ''),
                    station_name=validated.get('station_name', ''),
                    created_by=str(getattr(request.user, 'uid', '') or getattr(request.user, 'id', '') or ''),
                    extra_fields={
                        'case_type': validated.get('case_type', '1-5'),
                        'crime_type_master_id': validated.get('crime_type_master_id'),
                    },
                )
                return Response({'case_id': str(case.pk)}, status=status.HTTP_201_CREATED)
            except Exception as e:
                logger.exception(f"[CreateCaseView] Database insertion failed: {e}")
                return Response({'error': 'Failed to create case record.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class DetectedCasesView(EnrichDataMixin, APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from apps.cases.utils import get_cases_by_status
                queryset = get_cases_by_status('Detected')
                
                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                # Apply ?io filter
                io_name = request.query_params.get('io')
                if io_name:
                    from django.db.models import Q
                    queryset = queryset.filter(
                        Q(assigned_officer__iexact=io_name) | Q(assigned_officer_uid__iexact=io_name)
                    )

                # Apply ?category / ?head filter
                category = request.query_params.get('category') or request.query_params.get('head')
                if category:
                    from django.db.models import Q
                    norm_cat = category.replace('_', ' ').strip()
                    queryset = queryset.filter(
                        Q(module_key__iexact=category) |
                        Q(sub_category__iexact=category) |
                        Q(sub_category__iexact=norm_cat) |
                        Q(category_links__category__category_name__iexact=norm_cat) |
                        Q(category_links__category__category_code__iexact=category)
                    ).distinct()

                # Optional time range filter
                start_date = request.query_params.get('start_date')
                end_date = request.query_params.get('end_date')
                if start_date:
                    queryset = queryset.filter(created_at__date__gte=start_date)
                if end_date:
                    queryset = queryset.filter(created_at__date__lte=end_date)
                    
                from apps.cases.serializers import CaseRecordSerializer
                serializer = CaseRecordSerializer(queryset.order_by('-created_at'), many=True)
                data = serializer.data
                self._enrich_data(data)
                return Response(data)
            except Exception as e:
                logger.exception(f"[DetectedCasesView] Database error: {e}")
                return Response({'error': 'Failed to retrieve detected cases.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class IOWiseDetectedView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from django.db.models import Count
                from apps.cases.utils import get_cases_by_status
                queryset = get_cases_by_status('Detected')
                
                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                start_date = request.query_params.get('start_date')
                end_date = request.query_params.get('end_date')
                if start_date:
                    queryset = queryset.filter(created_at__date__gte=start_date)
                if end_date:
                    queryset = queryset.filter(created_at__date__lte=end_date)

                counts = queryset.values('assigned_officer', 'station_name').annotate(count=Count('id')).order_by('-count')
                
                results = []
                for c in counts:
                    name = c['assigned_officer']
                    results.append({
                        'io_uid': name, 
                        'io_name': name if name else 'Unassigned',
                        'io_rank': '',
                        'station_name': c['station_name'],
                        'detected_count': c['count']
                    })

                return Response(results)
            except Exception as e:
                logger.exception(f"[IOWiseDetectedView] Database error: {e}")
                return Response({'error': 'Failed to retrieve IO-wise detected counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class TimeWiseDetectedView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        target_schema, err_resp = _resolve_tenant_and_validate(request)
        if err_resp:
            return err_resp
        with TenantContext(target_schema):
            try:
                from django.db.models import Q
                from django.utils import timezone
                from datetime import timedelta
                from apps.cases.utils import get_cases_by_status
                queryset = get_cases_by_status('Detected')
                
                user = request.user
                if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                    stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                    queryset = queryset.filter(station_name__in=stations)

                now = timezone.now()
                month_1 = now - timedelta(days=30)
                months_3 = now - timedelta(days=90)
                months_6 = now - timedelta(days=180)
                year_1 = now - timedelta(days=365)

                under_1_month = queryset.filter(created_at__gte=month_1).count()
                months_1_to_3 = queryset.filter(created_at__gte=months_3, created_at__lt=month_1).count()
                months_3_to_6 = queryset.filter(created_at__gte=months_6, created_at__lt=months_3).count()
                months_6_to_12 = queryset.filter(created_at__gte=year_1, created_at__lt=months_6).count()
                more_than_1_year = queryset.filter(created_at__lt=year_1).count()
                
                results = [
                    {'period': 'Under 1 month', 'count': under_1_month},
                    {'period': '1 to 3 months', 'count': months_1_to_3},
                    {'period': '3 to 6 months', 'count': months_3_to_6},
                    {'period': '6 to 12 months', 'count': months_6_to_12},
                    {'period': 'More than 1 year', 'count': more_than_1_year},
                    {'period': 'Under 3 months (Total)', 'count': under_1_month + months_1_to_3}
                ]

                return Response(results)
            except Exception as e:
                logger.exception(f"[TimeWiseDetectedView] Database error: {e}")
                return Response({'error': 'Failed to retrieve Time-wise detected counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class ArrestedCaseWiseView(PendingCasesView):
    def get(self, request):
        try:
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('arrested')
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            io_name = request.query_params.get('io')
            if io_name:
                queryset = queryset.filter(assigned_officer=io_name)

            start_date = request.query_params.get('start_date')
            end_date = request.query_params.get('end_date')
            if start_date:
                queryset = queryset.filter(created_at__date__gte=start_date)
            if end_date:
                queryset = queryset.filter(created_at__date__lte=end_date)

            from apps.cases.serializers import CaseRecordSerializer
            
            paginator = StandardCasePagination()
            page = paginator.paginate_queryset(queryset.order_by('-created_at'), request)
            if page is not None:
                serializer = CaseRecordSerializer(page, many=True)
                data = serializer.data
                self._enrich_data(data)
                return paginator.get_paginated_response(data)
                
            serializer = CaseRecordSerializer(queryset.order_by('-created_at'), many=True)
            data = serializer.data
            self._enrich_data(data)
            return Response(data)
        except Exception as e:
            logger.exception(f'[ArrestedCaseWiseView] Database error: {e}')
            return Response({'error': 'Failed to retrieve arrested cases.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class IOWiseArrestedView(IOWisePendingView):
    def get(self, request):
        try:
            from django.db.models import Count
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('arrested')
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            start_date = request.query_params.get('start_date')
            end_date = request.query_params.get('end_date')
            if start_date:
                queryset = queryset.filter(created_at__date__gte=start_date)
            if end_date:
                queryset = queryset.filter(created_at__date__lte=end_date)

            counts = queryset.values('assigned_officer', 'station_name').annotate(count=Count('id')).order_by('-count')
            
            results = []
            for c in counts:
                name = c['assigned_officer']
                results.append({
                    'io_uid': name,
                    'io_name': name if name else 'Unassigned',
                    'io_rank': '',
                    'station_name': c['station_name'],
                    'pending_count': c['count']
                })

            return Response(results)
        except Exception as e:
            logger.exception(f'[IOWiseArrestedView] Database error: {e}')
            return Response({'error': 'Failed to retrieve IO-wise arrested counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class TimeWiseArrestedView(TimeWisePendingView):
    def get(self, request):
        try:
            from django.db.models import Q
            from django.utils import timezone
            from datetime import timedelta
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('arrested')
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            now = timezone.now()
            month_1 = now - timedelta(days=30)
            months_3 = now - timedelta(days=90)
            months_6 = now - timedelta(days=180)
            year_1 = now - timedelta(days=365)

            under_1_month = queryset.filter(created_at__gte=month_1).count()
            months_1_to_3 = queryset.filter(created_at__gte=months_3, created_at__lt=month_1).count()
            months_3_to_6 = queryset.filter(created_at__gte=months_6, created_at__lt=months_3).count()
            months_6_to_12 = queryset.filter(created_at__gte=year_1, created_at__lt=months_6).count()
            more_than_1_year = queryset.filter(created_at__lt=year_1).count()
            
            results = [
                {'period': 'Under 1 month', 'count': under_1_month},
                {'period': '1 to 3 months', 'count': months_1_to_3},
                {'period': '3 to 6 months', 'count': months_3_to_6},
                {'period': '6 to 12 months', 'count': months_6_to_12},
                {'period': 'More than 1 year', 'count': more_than_1_year},
                {'period': 'Under 3 months (Total)', 'count': under_1_month + months_1_to_3}
            ]

            return Response(results)
        except Exception as e:
            logger.exception(f'[TimeWiseArrestedView] Database error: {e}')
            return Response({'error': 'Failed to retrieve Time-wise arrested counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class RepeatOffenderCaseWiseView(PendingCasesView):

    def _enrich_data(self, data_list, station_names=None):
        from apps.cases.utils import get_repeat_offender_map
        _, case_to_info = get_repeat_offender_map(station_names=station_names)
        for item in data_list:
            case_id = item.get('id')
            if not case_id:
                continue
            if not isinstance(item.get('extra_fields'), dict):
                item['extra_fields'] = {}
            info = case_to_info.get(case_id)
            if info:
                item['accused'] = info['accused_name']
                item['accused_name'] = info['accused_name']
                item['extra_fields']['accused_name'] = info['accused_name']
                item['extra_fields']['accused'] = info['accused_name']
                item['extra_fields']['multiple_cr'] = info['multiple_cr']
            else:
                item['extra_fields']['accused_name'] = item.get('accused') or 'Unknown'
                item['extra_fields']['multiple_cr'] = '-'


    def get(self, request):
        try:
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('repeat_offender')
            
            user = request.user
            stations = None
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            io_name = request.query_params.get('io')
            if io_name:
                queryset = queryset.filter(assigned_officer=io_name)

            start_date = request.query_params.get('start_date')
            end_date = request.query_params.get('end_date')
            if start_date:
                queryset = queryset.filter(created_at__date__gte=start_date)
            if end_date:
                queryset = queryset.filter(created_at__date__lte=end_date)

            from apps.cases.serializers import CaseRecordSerializer
            
            paginator = StandardCasePagination()
            page = paginator.paginate_queryset(queryset.order_by('-created_at'), request)
            if page is not None:
                serializer = CaseRecordSerializer(page, many=True)
                data = serializer.data
                self._enrich_data(data, station_names=stations)
                return paginator.get_paginated_response(data)
                
            serializer = CaseRecordSerializer(queryset.order_by('-created_at'), many=True)
            data = serializer.data
            self._enrich_data(data, station_names=stations)
            return Response(data)
        except Exception as e:
            logger.exception(f'[RepeatOffenderCaseWiseView] Database error: {e}')
            return Response({'error': 'Failed to retrieve repeat offender cases.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class IOWiseRepeatOffenderView(IOWisePendingView):
    def get(self, request):
        try:
            from django.db.models import Count
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('repeat_offender')
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            start_date = request.query_params.get('start_date')
            end_date = request.query_params.get('end_date')
            if start_date:
                queryset = queryset.filter(created_at__date__gte=start_date)
            if end_date:
                queryset = queryset.filter(created_at__date__lte=end_date)

            counts = queryset.values('assigned_officer', 'station_name').annotate(count=Count('id')).order_by('-count')
            
            results = []
            for c in counts:
                name = c['assigned_officer']
                results.append({
                    'io_uid': name,
                    'io_name': name if name else 'Unassigned',
                    'io_rank': '',
                    'station_name': c['station_name'],
                    'pending_count': c['count']
                })

            return Response(results)
        except Exception as e:
            logger.exception(f'[IOWiseRepeatOffenderView] Database error: {e}')
            return Response({'error': 'Failed to retrieve IO-wise repeat offender counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class JuvenileCaseWiseView(PendingCasesView):
    def get(self, request):
        try:
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('juvenile')
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            io_name = request.query_params.get('io')
            if io_name:
                queryset = queryset.filter(assigned_officer=io_name)

            start_date = request.query_params.get('start_date')
            end_date = request.query_params.get('end_date')
            if start_date:
                queryset = queryset.filter(created_at__date__gte=start_date)
            if end_date:
                queryset = queryset.filter(created_at__date__lte=end_date)

            from apps.cases.serializers import CaseRecordSerializer
            
            paginator = StandardCasePagination()
            page = paginator.paginate_queryset(queryset.order_by('-created_at'), request)
            if page is not None:
                serializer = CaseRecordSerializer(page, many=True)
                data = serializer.data
                return paginator.get_paginated_response(data)
                
            serializer = CaseRecordSerializer(queryset.order_by('-created_at'), many=True)
            data = serializer.data
            return Response(data)
        except Exception as e:
            logger.exception(f'[JuvenileCaseWiseView] Database error: {e}')
            return Response({'error': 'Failed to retrieve juvenile cases.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class IOWiseJuvenileView(IOWisePendingView):
    def get(self, request):
        try:
            from django.db.models import Count
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('juvenile')
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            start_date = request.query_params.get('start_date')
            end_date = request.query_params.get('end_date')
            if start_date:
                queryset = queryset.filter(created_at__date__gte=start_date)
            if end_date:
                queryset = queryset.filter(created_at__date__lte=end_date)

            counts = queryset.values('assigned_officer', 'station_name').annotate(count=Count('id')).order_by('-count')
            
            results = []
            for c in counts:
                name = c['assigned_officer']
                results.append({
                    'io_uid': name,
                    'io_name': name if name else 'Unassigned',
                    'io_rank': '',
                    'station_name': c['station_name'],
                    'pending_count': c['count']
                })

            return Response(results)
        except Exception as e:
            logger.exception(f'[IOWiseJuvenileView] Database error: {e}')
            return Response({'error': 'Failed to retrieve IO-wise juvenile counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class TimeWiseJuvenileView(TimeWisePendingView):
    def get(self, request):
        try:
            from django.db.models import Q
            from django.utils import timezone
            from datetime import timedelta
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('juvenile')
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            now = timezone.now()
            month_1 = now - timedelta(days=30)
            months_3 = now - timedelta(days=90)
            months_6 = now - timedelta(days=180)
            year_1 = now - timedelta(days=365)

            under_1_month = queryset.filter(created_at__gte=month_1).count()
            months_1_to_3 = queryset.filter(created_at__gte=months_3, created_at__lt=month_1).count()
            months_3_to_6 = queryset.filter(created_at__gte=months_6, created_at__lt=months_3).count()
            months_6_to_12 = queryset.filter(created_at__gte=year_1, created_at__lt=months_6).count()
            more_than_1_year = queryset.filter(created_at__lt=year_1).count()
            
            results = [
                {'period': 'Under 1 month', 'count': under_1_month},
                {'period': '1 to 3 months', 'count': months_1_to_3},
                {'period': '3 to 6 months', 'count': months_3_to_6},
                {'period': '6 to 12 months', 'count': months_6_to_12},
                {'period': 'More than 1 year', 'count': more_than_1_year},
                {'period': 'Under 3 months (Total)', 'count': under_1_month + months_1_to_3}
            ]

            return Response(results)
        except Exception as e:
            logger.exception(f'[TimeWiseJuvenileView] Database error: {e}')
            return Response({'error': 'Failed to retrieve Time-wise juvenile counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class TimeWiseRepeatOffenderView(TimeWisePendingView):
    def get(self, request):
        try:
            from django.db.models import Q
            from django.utils import timezone
            from datetime import timedelta
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('repeat_offender')
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            now = timezone.now()
            month_1 = now - timedelta(days=30)
            months_3 = now - timedelta(days=90)
            months_6 = now - timedelta(days=180)
            year_1 = now - timedelta(days=365)

            under_1_month = queryset.filter(created_at__gte=month_1).count()
            months_1_to_3 = queryset.filter(created_at__gte=months_3, created_at__lt=month_1).count()
            months_3_to_6 = queryset.filter(created_at__gte=months_6, created_at__lt=months_3).count()
            months_6_to_12 = queryset.filter(created_at__gte=year_1, created_at__lt=months_6).count()
            more_than_1_year = queryset.filter(created_at__lt=year_1).count()
            
            results = [
                {'period': 'Under 1 month', 'count': under_1_month},
                {'period': '1 to 3 months', 'count': months_1_to_3},
                {'period': '3 to 6 months', 'count': months_3_to_6},
                {'period': '6 to 12 months', 'count': months_6_to_12},
                {'period': 'More than 1 year', 'count': more_than_1_year},
                {'period': 'Under 3 months (Total)', 'count': under_1_month + months_1_to_3}
            ]

            return Response(results)
        except Exception as e:
            logger.exception(f'[TimeWiseRepeatOffenderView] Database error: {e}')
            return Response({'error': 'Failed to retrieve Time-wise repeat offender counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


def _yes_no_answer(value):
    """'yes', 'no' or '' for a Yes / No answer or a checkbox (true = yes)."""
    answer = str(value if value is not None else '').strip().lower()
    if answer in ('yes', 'true', '1'):
        return 'yes'
    if answer in ('no', 'false', '0'):
        return 'no'
    return answer


def _nafis_pending_reasons(extra, table=None):
    """Why a case's fingerprint / NAFIS is pending ([] when done). `table` is
    its CaseForensics row (where the Common Form saves it), read first."""
    extra = extra if isinstance(extra, dict) else {}
    inv = extra.get('investigationNotes') or (extra.get('commonForm') or {}).get('investigationNotes') or {}

    # Older forms saved 'fingerprintVal' / 'nafisDate'; the Common Form's
    # Evidence checkboxes save fingerprint_taken / nafis_fingerprint
    # (true when ticked) with fingerprint_taken_date / nafis_fingerprint_date
    fp_val = _yes_no_answer(
        extra.get('fingerprintVal') or inv.get('fingerprintVal')
        or extra.get('fingerprint_taken') or extra.get('fingerprintTaken'))
    fp_date = str(extra.get('fingerprintDate') or inv.get('fingerprintDate')
                  or extra.get('fingerprint_taken_date') or '').strip()
    nafis_val = _yes_no_answer(
        extra.get('nafisFingerprint') or extra.get('nafis_fingerprint')
        or inv.get('nafisFingerprint'))
    nafis_date = str(extra.get('nafisDate') or inv.get('nafisDate')
                     or extra.get('nafis_fingerprint_date') or '').strip()
    if table is not None:
        if table.fingerprint_taken is not None:
            fp_val = 'yes' if table.fingerprint_taken else 'no'
        if table.fingerprint_taken_date:
            fp_date = table.fingerprint_taken_date.strftime('%d/%m/%Y')
        if table.nafis_fingerprint is not None:
            nafis_val = 'yes' if table.nafis_fingerprint else 'no'
        if table.nafis_fingerprint_date:
            nafis_date = table.nafis_fingerprint_date.strftime('%d/%m/%Y')

    # Pending: marked 'no', or without any date
    reasons = []
    if fp_val == 'no':
        reasons.append('Fingerprint Not Taken')
    elif fp_val == 'yes' and not fp_date:
        reasons.append('Fingerprint Date Missing')
    elif not fp_val and not fp_date:
        reasons.append('Fingerprint Pending')

    if nafis_val == 'no':
        reasons.append('NAFIS Not Taken')
    elif nafis_val == 'yes' and not nafis_date:
        reasons.append('NAFIS Date Missing')
    elif not nafis_val and not nafis_date:
        reasons.append('NAFIS Pending')
    return reasons


class NAFISCaseWiseView(PendingCasesView):
    def _enrich_data(self, data_list):
        # case_forensics (where the Common Form saves it) first, then the case JSON
        from apps.crimetab.models.common_form import CaseForensics
        forensics = {f.case_id: f for f in CaseForensics.objects.filter(
            case_id__in=[i.get('id') for i in data_list if i.get('id')])}
        for item in data_list:
            if not isinstance(item.get('extra_fields'), dict):
                item['extra_fields'] = {}
            extra = item['extra_fields']
            reasons = _nafis_pending_reasons(extra, forensics.get(item.get('id')))
            is_pending = bool(reasons)

            item['extra_fields']['nafis_status'] = 'Pending' if is_pending else 'Done'
            item['extra_fields']['nafis_status_color'] = 'red' if is_pending else 'green'
            item['extra_fields']['nafis_reason'] = ', '.join(reasons) if reasons else 'NAFIS Pending'
            item['extra_fields']['io_name'] = item.get('assigned_officer') or 'Unassigned'
            
            # Enrich Charge Sheet Date and Section/Act
            court = extra.get('court') or extra.get('commonForm', {}).get('court') or extra.get('courtDisposal') or {}
            cs_date = (
                extra.get('chargeSheetDate') or 
                extra.get('charge_sheet_date') or 
                extra.get('chargesheet_date') or 
                extra.get('csDate') or 
                court.get('chargeSheetDate') or 
                court.get('charge_sheet_date') or 
                court.get('chargesheet_date') or 
                ''
            )
            item['charge_sheet_date'] = cs_date
            item['extra_fields']['charge_sheet_date'] = cs_date

            from apps.cases.serializers import format_section_act
            sections = ''
            if extra.get('acts_sections'):
                sections = format_section_act(extra['acts_sections'])
            if not sections:
                for k in ['section_act', 'section', 'act_section', 'sections', 'sectionAct']:
                    if extra.get(k):
                        sections = format_section_act(extra[k])
                        if sections:
                            break
            if not sections and item.get('description'):
                sections = format_section_act(item['description'])

            item['section_act'] = sections
            item['extra_fields']['section_act'] = sections

    def get(self, request):
        try:
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('nafis')
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            io_name = request.query_params.get('io')
            if io_name:
                queryset = queryset.filter(assigned_officer=io_name)

            start_date = request.query_params.get('start_date')
            end_date = request.query_params.get('end_date')
            if start_date:
                queryset = queryset.filter(created_at__date__gte=start_date)
            if end_date:
                queryset = queryset.filter(created_at__date__lte=end_date)

            from apps.cases.serializers import NafisCaseRecordSerializer, CaseRecordSerializer
            
            paginator = StandardCasePagination()
            page = paginator.paginate_queryset(queryset.order_by('-created_at'), request)
            if page is not None:
                serializer = NafisCaseRecordSerializer(page, many=True)
                results = serializer.data
                page_number = paginator.page.number
                page_size = paginator.page.paginator.per_page
                for idx, row in enumerate(results):
                    row['sr_no'] = (page_number - 1) * page_size + idx + 1
                return paginator.get_paginated_response(results)
                
            serializer = NafisCaseRecordSerializer(queryset.order_by('-created_at'), many=True)
            results = serializer.data
            for idx, row in enumerate(results):
                row['sr_no'] = idx + 1
            return Response(results)
        except Exception as e:
            logger.exception(f'[NAFISCaseWiseView] Database error: {e}')
            return Response({'error': 'Failed to retrieve NAFIS cases.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class IOWiseNAFISView(IOWisePendingView):
    def get(self, request):
        try:
            from django.db.models import Count
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('nafis')
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            start_date = request.query_params.get('start_date')
            end_date = request.query_params.get('end_date')
            if start_date:
                queryset = queryset.filter(created_at__date__gte=start_date)
            if end_date:
                queryset = queryset.filter(created_at__date__lte=end_date)

            counts = queryset.values('assigned_officer', 'station_name').annotate(count=Count('id')).order_by('-count')
            
            results = []
            for c in counts:
                name = c['assigned_officer']
                results.append({
                    'io_uid': name,
                    'io_name': name if name else 'Unassigned',
                    'io_rank': '',
                    'station_name': c['station_name'],
                    'nafis_count': c['count'],
                    'pending_count': c['count']
                })

            return Response(results)
        except Exception as e:
            logger.exception(f'[IOWiseNAFISView] Database error: {e}')
            return Response({'error': 'Failed to retrieve IO-wise NAFIS counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

class TimeWiseNAFISView(TimeWisePendingView):
    def get(self, request):
        try:
            from django.db.models import Q
            from django.utils import timezone
            from datetime import timedelta
            from apps.cases.utils import get_cases_by_status
            queryset = get_cases_by_status('nafis')
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            now = timezone.now()
            month_1 = now - timedelta(days=30)
            months_3 = now - timedelta(days=90)
            months_6 = now - timedelta(days=180)
            year_1 = now - timedelta(days=365)

            under_1_month = queryset.filter(created_at__gte=month_1).count()
            months_1_to_3 = queryset.filter(created_at__gte=months_3, created_at__lt=month_1).count()
            months_3_to_6 = queryset.filter(created_at__gte=months_6, created_at__lt=months_3).count()
            months_6_to_12 = queryset.filter(created_at__gte=year_1, created_at__lt=months_6).count()
            more_than_1_year = queryset.filter(created_at__lt=year_1).count()
            
            results = [
                {'period': 'Under 1 month', 'count': under_1_month},
                {'period': '1 to 3 months', 'count': months_1_to_3},
                {'period': '3 to 6 months', 'count': months_3_to_6},
                {'period': '6 to 12 months', 'count': months_6_to_12},
                {'period': 'More than 1 year', 'count': more_than_1_year},
                {'period': 'Under 3 months (Total)', 'count': under_1_month + months_1_to_3}
            ]

            return Response(results)
        except Exception as e:
            logger.exception(f'[TimeWiseNAFISView] Database error: {e}')
            return Response({'error': 'Failed to retrieve Time-wise NAFIS counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class NafisActionView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def post(self, request, pk):
        try:
            case = CaseRecord.objects.get(pk=pk)
            from apps.users.models import NotificationRecord
            
            target_uid = case.assigned_officer_uid
            officer_name = case.assigned_officer or 'Investigating Officer'

            title = f"Action Required: NAFIS Pending for {case.case_number}"
            body = f"Please upload NAFIS fingerprint and update Charge Sheet details for case {case.case_number} registered at {case.station_name} immediately."
            
            NotificationRecord.objects.create(
                target_user_uid=target_uid or '',
                target_station_name=case.station_name,
                title=title,
                body=body,
                category='reminder',
                registration_uid=case.case_number,
                status='pending'
            )
            
            from apps.core.models import AuditLog
            AuditLog.objects.create(
                event='action_taken_on_case',
                category='case',
                uid=request.user.pk,
                user_name=getattr(request.user, 'name', ''),
                user_role=getattr(request.user, 'role', ''),
                station_name=getattr(request.user, 'station_name', ''),
                action_details=f"NAFIS Reminder sent to IO for case {case.case_number}",
                metadata={'case_id': str(case.pk), 'assigned_officer_uid': target_uid}
            )
            
            return Response({'status': 'success', 'message': f'Reminder sent to IO for case {case.case_number}.'})
            
        except CaseRecord.DoesNotExist:
            return Response({'error': 'Case not found.'}, status=status.HTTP_404_NOT_FOUND)
        except Exception as e:
            logger.exception(f"[NafisActionView] Error: {e}")
            return Response({'error': 'Failed to send action.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)



def extract_case_victims(case):
    """
    Extracts a list of normalized victim dictionaries from a CaseRecord.
    Handles nested commonForm['victims'], extra_fields['victims'],
    extra_fields['persons'], cheating_victims, pocso_victims, or top-level fields.
    """
    import re
    extra = case.extra_fields if isinstance(case.extra_fields, dict) else {}
    cf = extra.get('commonForm') or extra.get('common_form') or {}
    if not isinstance(cf, dict):
        cf = {}

    mod = str(case.module_key or '').lower().strip()
    sub = str(case.sub_category or '').lower().strip()
    status_str = str(case.status or '').lower().strip()
    is_missing_case = (
        mod in ['missing', 'kidnapping'] or
        'missing' in sub or
        'kidnapping' in sub
    )
    is_traced_case = is_missing_case and (
        status_str in ['detected', 'disposal', 'disposed', 'closed', 'resolved', 'traced']
    )
    is_pending_tracing_case = is_missing_case and not is_traced_case

    def parse_gender(val):
        g = str(val or '').lower().strip()
        if g in ['male', 'm', 'पुरुष']:
            return 'male'
        elif g in ['female', 'f', 'स्त्री', 'महिला']:
            return 'female'
        elif g in ['transgender', 'trans', 'tg', 'तृतीयपंथी']:
            return 'transgender'
        elif g:
            return 'other'
        return ''

    def parse_age(val):
        if val is None or val == '':
            return None
        try:
            m = re.search(r'\d+', str(val))
            if m:
                return int(m.group(0))
        except Exception:
            pass
        return None

    def parse_bool(val):
        if val is True:
            return True
        st = str(val or '').lower().strip()
        return st in ['yes', 'y', 'true', '1']

    def parse_condition(val):
        c = str(val or '').lower().strip()
        if any(w in c for w in ['injur', 'जखमी']):
            return 'injured'
        elif any(w in c for w in ['deceas', 'dead', 'मयत', 'मृत']):
            return 'deceased'
        return ''

    victim_records = []

    candidates = (
        cf.get('victims') or
        extra.get('victims') or
        extra.get('cheating_victims') or
        extra.get('pocso_victims') or
        cf.get('persons') or
        extra.get('persons')
    )

    if isinstance(candidates, list) and candidates:
        for v in candidates:
            if not isinstance(v, dict):
                continue
            role = str(v.get('role') or v.get('person_type') or '').lower().strip()
            if ('persons' in str(candidates) or 'person' in str(candidates)) and role and 'victim' not in role:
                continue

            g = parse_gender(v.get('gender') or v.get('victim_gender') or v.get('cheating_victim_gender'))
            age = parse_age(v.get('age') or v.get('victim_age') or v.get('cheating_victim_age'))
            pwd = parse_bool(v.get('pwd') or v.get('victim_pwd') or v.get('disability'))
            mv = parse_bool(v.get('mentally_vulnerable') or v.get('is_mentally_vulnerable'))
            cond = parse_condition(v.get('status') or v.get('condition') or v.get('injured_deceased') or v.get('health_status'))

            if not g and (mod in ['crime_women', '498_a_ipc'] or 'women' in sub):
                g = 'female'
            if age is None and (mod in ['pocso'] or 'pocso' in sub):
                age = 15

            victim_records.append({
                'gender': g,
                'age': age,
                'pwd': pwd,
                'mentally_vulnerable': mv,
                'condition': cond,
                'is_missing': is_missing_case,
                'is_traced': is_traced_case,
                'is_pending_tracing': is_pending_tracing_case,
            })

    if not victim_records:
        g = parse_gender(
            cf.get('victim_gender') or extra.get('victim_gender') or
            extra.get('pocso_victim_gender') or extra.get('caw_victim_gender') or
            extra.get('cheating_victim_gender') or extra.get('missing_person_gender')
        )
        age = parse_age(
            cf.get('victim_age') or extra.get('victim_age') or
            extra.get('pocso_victim_age') or extra.get('caw_victim_age') or
            extra.get('cheating_victim_age') or extra.get('missing_person_age')
        )
        pwd = parse_bool(cf.get('pwd') or extra.get('pwd') or extra.get('victim_pwd'))
        mv = parse_bool(cf.get('mentally_vulnerable') or extra.get('mentally_vulnerable'))
        cond = parse_condition(
            cf.get('injured_deceased') or extra.get('injured_deceased') or
            cf.get('condition') or extra.get('condition') or
            cf.get('victim_condition') or extra.get('victim_condition')
        )

        if not g and (mod in ['crime_women', '498_a_ipc'] or 'women' in sub):
            g = 'female'
        if age is None and (mod in ['pocso'] or 'pocso' in sub):
            age = 15

        victim_records.append({
            'gender': g,
            'age': age,
            'pwd': pwd,
            'mentally_vulnerable': mv,
            'condition': cond,
            'is_missing': is_missing_case,
            'is_traced': is_traced_case,
            'is_pending_tracing': is_pending_tracing_case,
        })

    return victim_records


def victim_matches_single_filter(v, k):
    g = v.get('gender', '')
    age = v.get('age')
    pwd = v.get('pwd', False)
    mv = v.get('mentally_vulnerable', False)
    cond = v.get('condition', '')
    is_missing = v.get('is_missing', False)
    is_traced = v.get('is_traced', False)
    is_pending_tracing = v.get('is_pending_tracing', False)

    if k in ['male', 'male_victims']:
        return g == 'male'
    elif k in ['female', 'female_victims']:
        return g == 'female'
    elif k in ['transgender', 'transgender_victims']:
        return g == 'transgender'
    elif k in ['other', 'other_gender', 'other_victims']:
        return g == 'other'
    elif k in ['adult', 'adult_victims']:
        return age is not None and 18 <= age < 60
    elif k in ['pwd', 'disability']:
        return bool(pwd)
    elif k in ['minor', 'child', 'minor_under_18']:
        return age is not None and age < 18
    elif k in ['minor_male']:
        return age is not None and age < 18 and g == 'male'
    elif k in ['minor_female']:
        return age is not None and age < 18 and g == 'female'
    elif k in ['women']:
        return g == 'female' and (age is None or age >= 18)
    elif k in ['senior', 'senior_citizen', 'senior_60_plus']:
        return age is not None and age >= 60
    elif k in ['senior_male']:
        return age is not None and age >= 60 and g == 'male'
    elif k in ['senior_female']:
        return age is not None and age >= 60 and g == 'female'
    elif k in ['mentally_vulnerable']:
        return bool(mv)
    elif k in ['injured', 'injured_victims']:
        return cond == 'injured'
    elif k in ['deceased', 'deceased_victims']:
        return cond == 'deceased'
    elif k in ['missing', 'missing_victims']:
        return bool(is_missing)
    elif k in ['traced', 'victims_traced']:
        return bool(is_traced)
    elif k in ['pending_tracing', 'victims_pending_tracing']:
        return bool(is_pending_tracing)
    elif k in ['age_below_5', 'below_5']:
        return age is not None and age < 5
    elif k in ['age_5_10', '5_10']:
        return age is not None and 5 <= age <= 10
    elif k in ['age_11_15', '11_15']:
        return age is not None and 11 <= age <= 15
    elif k in ['age_16_18', '16_18']:
        return age is not None and 16 <= age <= 18
    elif k in ['age_18_59', '18_59']:
        return age is not None and 18 <= age <= 59
    elif k in ['age_60_plus', '60_plus', '60_above', 'above_60', 'age_above_60']:
        return age is not None and age >= 60
    return False

GENDER_KEYS = {'male', 'male_victims', 'female', 'female_victims', 'transgender', 'transgender_victims', 'other', 'other_gender', 'other_victims'}
SPECIAL_KEYS = {'adult', 'adult_victims', 'pwd', 'disability', 'minor', 'child', 'minor_under_18', 'minor_male', 'minor_female', 'women', 'senior', 'senior_citizen', 'senior_60_plus', 'senior_male', 'senior_female', 'mentally_vulnerable'}
CONDITION_KEYS = {'injured', 'injured_victims', 'deceased', 'deceased_victims', 'missing', 'missing_victims', 'traced', 'victims_traced', 'pending_tracing', 'victims_pending_tracing'}
AGE_KEYS = {'age_below_5', 'below_5', 'age_5_10', '5_10', 'age_11_15', '11_15', 'age_16_18', '16_18', 'age_18_59', '18_59', 'age_60_plus', '60_plus', '60_above', 'above_60', 'age_above_60'}
KNOWN_VICTIM_FILTER_KEYS = GENDER_KEYS | SPECIAL_KEYS | CONDITION_KEYS | AGE_KEYS


def case_matches_victim_filter(case, filter_key):
    """Checks if any victim in the case matches the specified filter key(s)."""
    if not filter_key or filter_key.lower() in ['all', 'total', 'total_victims']:
        return True

    raw_keys = [k.strip().lower() for k in str(filter_key).split(',') if k.strip()]
    raw_keys = [k for k in raw_keys if k not in ['all', 'total', 'total_victims']]
    # Align with frontend: ignore unknown or malformed keys (analogous to Set.intersection in Flutter)
    valid_keys = [k for k in raw_keys if k in KNOWN_VICTIM_FILTER_KEYS]
    if not valid_keys:
        return True

    victims = extract_case_victims(case)
    if not victims:
        return False

    selected_gender = [k for k in valid_keys if k in GENDER_KEYS]
    selected_special = [k for k in valid_keys if k in SPECIAL_KEYS]
    selected_condition = [k for k in valid_keys if k in CONDITION_KEYS]
    selected_age = [k for k in valid_keys if k in AGE_KEYS]

    # 1. First check if any single victim satisfies all active groups
    for v in victims:
        if selected_gender and not any(victim_matches_single_filter(v, k) for k in selected_gender):
            continue
        if selected_special and not any(victim_matches_single_filter(v, k) for k in selected_special):
            continue
        if selected_condition and not any(victim_matches_single_filter(v, k) for k in selected_condition):
            continue
        if selected_age and not any(victim_matches_single_filter(v, k) for k in selected_age):
            continue
        return True

    # 2. Also check if the case as a whole satisfies each group across its victims
    if selected_gender and not any(any(victim_matches_single_filter(v, k) for k in selected_gender) for v in victims):
        return False
    if selected_special and not any(any(victim_matches_single_filter(v, k) for k in selected_special) for v in victims):
        return False
    if selected_condition and not any(any(victim_matches_single_filter(v, k) for k in selected_condition) for v in victims):
        return False
    if selected_age and not any(any(victim_matches_single_filter(v, k) for k in selected_age) for v in victims):
        return False

    return True


def apply_victim_filter_queryset(queryset, victim_filter):
    """
    Applies victim filtering to a queryset.
    Uses .only(...) to fetch only required fields for matching, reducing DB load and memory.
    """
    if not victim_filter or str(victim_filter).lower().strip() in ['all', 'total', 'total_victims', '']:
        return queryset

    raw_keys = [k.strip().lower() for k in str(victim_filter).split(',') if k.strip()]
    raw_keys = [k for k in raw_keys if k not in ['all', 'total', 'total_victims']]
    valid_keys = [k for k in raw_keys if k in KNOWN_VICTIM_FILTER_KEYS]
    if not valid_keys:
        return queryset

    filtered_candidates = queryset.only('id', 'extra_fields', 'module_key', 'sub_category', 'status')
    matching_ids = [str(c.id) for c in filtered_candidates if case_matches_victim_filter(c, victim_filter)]
    if not matching_ids:
        return queryset.none()
    return queryset.filter(id__in=matching_ids)


class VictimCaseWiseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        try:
            from django.db.models import Q
            from apps.cases.utils import get_victim_cases
            queryset = get_victim_cases()

            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            target_station = request.query_params.get('station_name')
            if target_station and target_station != 'All Stations':
                queryset = queryset.filter(station_name=target_station)

            category = request.query_params.get('category') or request.query_params.get('crime_type')
            if category:
                if category.lower() == 'itsso':
                    from apps.cases.itsso_service import ItssoService
                    queryset = ItssoService.get_itsso_cases_queryset()
                else:
                    norm_cat = category.replace('_', ' ').strip()
                    queryset = queryset.filter(
                        Q(module_key__iexact=category) |
                        Q(sub_category__iexact=category) |
                        Q(sub_category__iexact=norm_cat) |
                        Q(category_links__category__category_name__iexact=norm_cat) |
                        Q(category_links__category__category_code__iexact=category)
                    ).distinct()

            start_date = request.query_params.get('start_date')
            end_date = request.query_params.get('end_date')
            if start_date:
                queryset = queryset.filter(created_at__date__gte=start_date)
            if end_date:
                queryset = queryset.filter(created_at__date__lte=end_date)

            victim_filter = request.query_params.get('victim_filter') or request.query_params.get('filter_type')
            queryset = apply_victim_filter_queryset(queryset, victim_filter)

            from apps.cases.serializers import CaseRecordSerializer
            paginator = PageNumberPagination()
            page = paginator.paginate_queryset(queryset.order_by('-created_at'), request)
            if page is not None:
                serializer = CaseRecordSerializer(page, many=True)
                return paginator.get_paginated_response(serializer.data)

            serializer = CaseRecordSerializer(queryset.order_by('-created_at'), many=True)
            return Response(serializer.data)
        except Exception as e:
            logger.exception(f"[VictimCaseWiseView] Database error: {e}")
            return Response({'error': 'Failed to retrieve victim cases.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class VictimStatsView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        try:
            from apps.cases.utils import get_victim_cases
            queryset = get_victim_cases()
            
            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            target_station = request.query_params.get('station_name')
            if target_station and target_station != 'All Stations':
                queryset = queryset.filter(station_name=target_station)

            stats = {
                # Legacy keys for backward compatibility
                'gender': {'male': 0, 'female': 0, 'transgender': 0, 'other': 0},
                'age': {
                    'minor': 0, 'adult': 0, 'senior': 0,
                    'below_5': 0, '5_10': 0, '11_15': 0, '16_18': 0, '18_59': 0, 'above_60': 0,
                },
                'total_victims': 0,
                'male': 0,
                'female': 0,
                'transgender': 0,
                'other': 0,
                'adult': 0,
                'pwd': 0,
                'minor': 0,
                'minor_male': 0,
                'minor_female': 0,
                'women': 0,
                'senior': 0,
                'senior_male': 0,
                'senior_female': 0,
                'mentally_vulnerable': 0,
                'injured': 0,
                'deceased': 0,
                'missing': 0,
                'traced': 0,
                'pending_tracing': 0,
                'age_categories': {
                    'below_5': 0,
                    '5_10': 0,
                    '11_15': 0,
                    '16_18': 0,
                    '18_59': 0,
                    'above_60': 0,
                },
            }

            total_victims_count = 0
            for case in queryset.only('id', 'extra_fields', 'module_key', 'sub_category', 'status'):
                victims = extract_case_victims(case)
                for v in victims:
                    total_victims_count += 1
                    g = v.get('gender')
                    age = v.get('age')
                    pwd = v.get('pwd')
                    mv = v.get('mentally_vulnerable')
                    cond = v.get('condition')
                    is_missing = v.get('is_missing')
                    is_traced = v.get('is_traced')
                    is_pending = v.get('is_pending_tracing')

                    if g == 'male':
                        stats['male'] += 1
                        stats['gender']['male'] += 1
                    elif g == 'female':
                        stats['female'] += 1
                        stats['gender']['female'] += 1
                        # 'women' tracks adult females (age >= 18 or unspecified in women crime modules),
                        # distinct from minor girls counted under 'minor_female'.
                        if age is None or age >= 18:
                            stats['women'] += 1
                    elif g == 'transgender':
                        stats['transgender'] += 1
                        stats['gender']['transgender'] += 1
                        stats['gender']['other'] += 1
                    elif g == 'other':
                        stats['other'] += 1
                        stats['gender']['other'] += 1

                    if age is not None:
                        if age < 18:
                            stats['minor'] += 1
                            stats['age']['minor'] += 1
                            if g == 'male':
                                stats['minor_male'] += 1
                            elif g == 'female':
                                stats['minor_female'] += 1
                        elif age >= 60:
                            stats['senior'] += 1
                            stats['age']['senior'] += 1
                            if g == 'male':
                                stats['senior_male'] += 1
                            elif g == 'female':
                                stats['senior_female'] += 1
                        else:
                            stats['adult'] += 1
                            stats['age']['adult'] += 1

                        # Age brackets
                        if age < 5:
                            stats['age_categories']['below_5'] += 1
                            stats['age']['below_5'] += 1
                        elif 5 <= age <= 10:
                            stats['age_categories']['5_10'] += 1
                            stats['age']['5_10'] += 1
                        elif 11 <= age <= 15:
                            stats['age_categories']['11_15'] += 1
                            stats['age']['11_15'] += 1
                        elif 16 <= age <= 18:
                            stats['age_categories']['16_18'] += 1
                            stats['age']['16_18'] += 1
                        elif 19 <= age <= 59:
                            stats['age_categories']['18_59'] += 1
                            stats['age']['18_59'] += 1
                        elif age >= 60:
                            stats['age_categories']['above_60'] += 1
                            stats['age']['above_60'] += 1

                    if pwd:
                        stats['pwd'] += 1
                    if mv:
                        stats['mentally_vulnerable'] += 1
                    if cond == 'injured':
                        stats['injured'] += 1
                    elif cond == 'deceased':
                        stats['deceased'] += 1

                    if is_missing:
                        stats['missing'] += 1
                    if is_traced:
                        stats['traced'] += 1
                    if is_pending:
                        stats['pending_tracing'] += 1

            stats['total_victims'] = total_victims_count

            return Response({'stats': stats, 'total_cases': queryset.count()})
        except Exception as e:
            logger.exception(f"[VictimStatsView] Database error: {e}")
            return Response({'error': 'Failed to retrieve victim stats.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class VictimTimeWiseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        try:
            from apps.cases.utils import get_victim_cases
            from django.utils import timezone
            from datetime import timedelta
            queryset = get_victim_cases()

            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            target_station = request.query_params.get('station_name')
            if target_station and target_station != 'All Stations':
                queryset = queryset.filter(station_name=target_station)

            victim_filter = request.query_params.get('victim_filter') or request.query_params.get('filter_type')
            queryset = apply_victim_filter_queryset(queryset, victim_filter)

            now = timezone.now()
            month_1 = now - timedelta(days=30)
            months_3 = now - timedelta(days=90)
            months_6 = now - timedelta(days=180)
            year_1 = now - timedelta(days=365)

            under_1_month = queryset.filter(created_at__gte=month_1).count()
            months_1_to_3 = queryset.filter(created_at__gte=months_3, created_at__lt=month_1).count()
            months_3_to_6 = queryset.filter(created_at__gte=months_6, created_at__lt=months_3).count()
            months_6_to_12 = queryset.filter(created_at__gte=year_1, created_at__lt=months_6).count()
            more_than_1_year = queryset.filter(created_at__lt=year_1).count()
            
            results = [
                {'period': 'Under 1 month', 'count': under_1_month},
                {'period': '1 to 3 months', 'count': months_1_to_3},
                {'period': '3 to 6 months', 'count': months_3_to_6},
                {'period': '6 to 12 months', 'count': months_6_to_12},
                {'period': 'More than 1 year', 'count': more_than_1_year},
                {'period': 'Under 3 months (Total)', 'count': under_1_month + months_1_to_3}
            ]

            return Response(results)
        except Exception as e:
            logger.exception(f'[VictimTimeWiseView] Database error: {e}')
            return Response({'error': 'Failed to retrieve Time-wise victim counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class VictimIOWiseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        try:
            from django.db.models import Count
            from apps.cases.utils import get_victim_cases
            queryset = get_victim_cases()

            user = request.user
            if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
                stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                queryset = queryset.filter(station_name__in=stations)

            target_station = request.query_params.get('station_name')
            if target_station and target_station != 'All Stations':
                queryset = queryset.filter(station_name=target_station)

            victim_filter = request.query_params.get('victim_filter') or request.query_params.get('filter_type')
            queryset = apply_victim_filter_queryset(queryset, victim_filter)

            counts = queryset.values('assigned_officer', 'station_name').annotate(count=Count('id')).order_by('-count')
            results = []
            for c in counts:
                name = c['assigned_officer']
                results.append({
                    'io_uid': name,
                    'io_name': name if name else 'Unassigned',
                    'io_rank': '',
                    'station_name': c['station_name'],
                    'victim_count': c['count'],
                    'pending_count': c['count'],
                })

            return Response(results)
        except Exception as e:
            logger.exception(f"[VictimIOWiseView] Database error: {e}")
            return Response({'error': 'Failed to retrieve IO-wise victim counts.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


from apps.cases.serializers import ItssoCaseRecordSerializer
from apps.cases.itsso_service import ItssoService

def _itsso_period_q(period):
    """Q of the created_at range of a Time Wise bucket (same ranges as
    ItssoTimeWiseView), or None for an unknown period."""
    from datetime import timedelta
    from django.db.models import Q
    from django.utils import timezone
    now = timezone.now()
    d = lambda days: now - timedelta(days=days)
    return {
        'Under 1 month': Q(created_at__gte=d(30)),
        '1 to 3 months': Q(created_at__gte=d(90), created_at__lt=d(30)),
        '3 to 6 months': Q(created_at__gte=d(180), created_at__lt=d(90)),
        '6 to 12 months': Q(created_at__gte=d(365), created_at__lt=d(180)),
        'More than 1 year': Q(created_at__lt=d(365)),
        'Under 3 months (Total)': Q(created_at__gte=d(90)),
    }.get((period or '').strip())


class ItssoCasesView(APIView):
    """Optional filters: period (a Time Wise bucket) and io (an IO Wise
    io_uid; 'Unassigned' or empty means no assigned officer)."""
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        from django.db.models import Q
        queryset = ItssoService.get_itsso_cases_queryset()

        user = request.user
        if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
            stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
            queryset = queryset.filter(station_name__in=stations)

        target_station = request.query_params.get('station_name')
        if target_station and target_station != 'All Stations':
            queryset = queryset.filter(station_name=target_station)

        status_param = request.query_params.get('status')
        if status_param:
            st = status_param.lower().strip()
            if st in ['disposal', 'disposed', 'closed']:
                # Has charge sheet number
                queryset = queryset.filter(
                    Q(extra_fields__has_key='charge_sheet_number') | 
                    Q(extra_fields__has_key='charge_sheet_no') | 
                    Q(extra_fields__has_key='cc_st_number') | 
                    Q(extra_fields__has_key='ccStNumber')
                ).exclude(
                    Q(extra_fields__charge_sheet_number='') | 
                    Q(extra_fields__charge_sheet_no='') | 
                    Q(extra_fields__cc_st_number='') | 
                    Q(extra_fields__ccStNumber='')
                )
            elif st in ['pending', 'open']:
                # No charge sheet number
                has_cs_q = (
                    Q(extra_fields__has_key='charge_sheet_number') | 
                    Q(extra_fields__has_key='charge_sheet_no') | 
                    Q(extra_fields__has_key='cc_st_number') | 
                    Q(extra_fields__has_key='ccStNumber')
                ) & ~Q(extra_fields__charge_sheet_number='') & ~Q(extra_fields__charge_sheet_no='') & ~Q(extra_fields__cc_st_number='') & ~Q(extra_fields__ccStNumber='')
                queryset = queryset.exclude(has_cs_q)

        # Drill-down from the Time Wise / IO Wise tabs
        period_q = _itsso_period_q(request.query_params.get('period'))
        if period_q is not None:
            queryset = queryset.filter(period_q)
        if 'io' in request.query_params:
            io = request.query_params.get('io', '').strip()
            if io and io != 'Unassigned':
                queryset = queryset.filter(assigned_officer=io)
            else:
                queryset = queryset.filter(Q(assigned_officer__isnull=True) | Q(assigned_officer=''))

        paginator = StandardCasePagination()
        page = paginator.paginate_queryset(queryset.order_by('-created_at'), request)
        if page is not None:
            serializer = ItssoCaseRecordSerializer(page, many=True)
            results = serializer.data
            page_number = paginator.page.number
            page_size = paginator.page.paginator.per_page
            for idx, row in enumerate(results):
                row['sr_no'] = (page_number - 1) * page_size + idx + 1
            return paginator.get_paginated_response(results)

        serializer = ItssoCaseRecordSerializer(queryset.order_by('-created_at'), many=True)
        results = serializer.data
        for idx, row in enumerate(results):
            row['sr_no'] = idx + 1
        return Response(results)


class ItssoIOWiseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        from django.db.models import Q, Count
        queryset = ItssoService.get_itsso_cases_queryset()

        user = request.user
        if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
            stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
            queryset = queryset.filter(station_name__in=stations)

        target_station = request.query_params.get('station_name')
        if target_station and target_station != 'All Stations':
            queryset = queryset.filter(station_name=target_station)
            
        status_param = request.query_params.get('status')
        if status_param:
            st = status_param.lower().strip()
            if st in ['disposal', 'disposed', 'closed']:
                queryset = queryset.exclude(extra_fields__charge_sheet_date__isnull=True).exclude(extra_fields__charge_sheet_date__exact='')
            elif st in ['pending', 'open']:
                queryset = queryset.filter(Q(extra_fields__charge_sheet_date__isnull=True) | Q(extra_fields__charge_sheet_date__exact=''))

        counts = queryset.values('assigned_officer', 'station_name').annotate(count=Count('id')).order_by('-count')
        results = []
        for c in counts:
            name = c['assigned_officer']
            results.append({
                'io_uid': name,
                'io_name': name if name else 'Unassigned',
                'io_rank': '',
                'station_name': c['station_name'],
                'itsso_count': c['count'],
                'pending_count': c['count']
            })

        return Response(results)

class ItssoTimeWiseView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        from django.db.models import Q
        from django.utils import timezone
        from datetime import timedelta
        
        queryset = ItssoService.get_itsso_cases_queryset()

        user = request.user
        if not (check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')):
            stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
            queryset = queryset.filter(station_name__in=stations)

        target_station = request.query_params.get('station_name')
        if target_station and target_station != 'All Stations':
            queryset = queryset.filter(station_name=target_station)

        status_param = request.query_params.get('status')
        if status_param:
            st = status_param.lower().strip()
            if st in ['disposal', 'disposed', 'closed']:
                queryset = queryset.exclude(extra_fields__charge_sheet_date__isnull=True).exclude(extra_fields__charge_sheet_date__exact='')
            elif st in ['pending', 'open']:
                queryset = queryset.filter(Q(extra_fields__charge_sheet_date__isnull=True) | Q(extra_fields__charge_sheet_date__exact=''))

        periods = ('Under 1 month', '1 to 3 months', '3 to 6 months', '6 to 12 months',
                   'More than 1 year', 'Under 3 months (Total)')
        results = [{'period': p, 'count': queryset.filter(_itsso_period_q(p)).count()} for p in periods]
        return Response(results)


class ItssoActionView(APIView):
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def post(self, request, pk):
        try:
            case = CaseRecord.objects.get(pk=pk)
            # Make sure it's a POCSO case
            mod = str(case.module_key or '').lower()
            sub = str(case.sub_category or '').lower()
            if 'pocso' not in mod and 'pocso' not in sub:
                return Response({'error': 'Not a POCSO case.'}, status=status.HTTP_400_BAD_REQUEST)
                
            from apps.users.models import NotificationRecord
            
            target_uid = case.assigned_officer_uid
            officer_name = case.assigned_officer or 'Investigating Officer'
            
            if not target_uid:
                # Fallback: maybe we want to notify by station if no IO is assigned
                pass

            title = f"Action Required: Charge Sheet Pending for {case.case_number}"
            body = f"Please update the Charge Sheet Number for POCSO case {case.case_number} registered at {case.station_name} immediately."
            
            NotificationRecord.objects.create(
                target_user_uid=target_uid,
                target_station_name=case.station_name,
                title=title,
                body=body,
                category='reminder',
                registration_uid=case.case_number,
                status='pending'
            )
            
            # Optional: Log the action in AuditLog
            from apps.core.models import AuditLog
            AuditLog.objects.create(
                event='action_taken_on_case',
                category='case',
                uid=request.user.pk,
                user_name=getattr(request.user, 'name', ''),
                user_role=getattr(request.user, 'role', ''),
                station_name=getattr(request.user, 'station_name', ''),
                action_details=f"Reminder sent to IO for case {case.case_number}",
                metadata={'case_id': str(case.pk), 'assigned_officer_uid': target_uid}
            )
            
            return Response({'status': 'success', 'message': 'Reminder sent to IO.'})
            
        except CaseRecord.DoesNotExist:
            return Response({'error': 'Case not found.'}, status=status.HTTP_404_NOT_FOUND)
        except Exception as e:
            logger.exception(f"[ItssoActionView] Error: {e}")
            return Response({'error': 'Failed to send action.'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class DarCasesListView(APIView):
    """
    API endpoint for DAR (Detailed Accident Report) Road Accident cases.
    Provides:
    - Summary Cards (Total DAR, DAR Form Filled, DAR Form Pending)
    - Tabular records (Sr. No., CR No., Act & Section, IO Name, Status: Pending/Filled, Status Color)
    - Filtering by Status ('all', 'pending', 'filled') and Police Station
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request, *args, **kwargs):
        user = request.user
        if not user or not user.is_authenticated:
            raise exceptions.NotAuthenticated("Authentication credentials were not provided.")

        try:
            from apps.cases.dar_service import RoadAccidentDarService
            from apps.core.tenancy import get_active_tenant_schema, set_tenant_schema

            # Ensure active tenant schema
            schema = getattr(request, 'state_schema', None) or get_active_tenant_schema(request)
            if not schema or schema == 'public':
                schema = getattr(user, 'state_schema', None) or 'maharashtra'
            set_tenant_schema(schema)

            can_view_all = (
                getattr(user, 'is_superuser', False)
                or getattr(user, 'is_staff', False)
                or check_dynamic_permission(user, 'district:view_data')
                or check_dynamic_permission(user, 'state:view_all')
            )

            target_station = request.query_params.get('station_name')
            status_param = request.query_params.get('status')
            search_param = request.query_params.get('search')
            allowed_stations = None

            if not can_view_all:
                user_stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                user_stations = [s for s in user_stations if s]
                if target_station:
                    if target_station not in user_stations:
                        raise exceptions.PermissionDenied("You do not have access to view data for this police station.")
                else:
                    allowed_stations = user_stations

            service = RoadAccidentDarService(
                station_name=target_station,
                allowed_stations=allowed_stations
            )

            summary, cases_data = service.get_cases_data(
                status_filter=status_param,
                search=search_param
            )

            # Support pagination if requested
            page_param = request.query_params.get('page')
            page_size_param = request.query_params.get('page_size')
            if page_param or page_size_param:
                try:
                    p = max(1, int(page_param or 1))
                    ps = max(1, min(200, int(page_size_param or 20)))
                    start = (p - 1) * ps
                    end = start + ps
                    paginated_cases = cases_data[start:end]
                    return Response({
                        'summary': summary,
                        'stats': summary,
                        'total_dar': summary.get('total_dar', 0),
                        'dar_form_filled': summary.get('dar_filled', 0),
                        'dar_form_pending': summary.get('dar_pending', 0),
                        'dar_filled': summary.get('dar_filled', 0),
                        'dar_pending': summary.get('dar_pending', 0),
                        'total_count': len(cases_data),
                        'page': p,
                        'page_size': ps,
                        'count': len(paginated_cases),
                        'results': paginated_cases,
                        'cases': paginated_cases,
                    }, status=status.HTTP_200_OK)
                except (ValueError, TypeError):
                    pass

            return Response({
                'summary': summary,
                'stats': summary,
                'total_dar': summary.get('total_dar', 0),
                'dar_form_filled': summary.get('dar_filled', 0),
                'dar_form_pending': summary.get('dar_pending', 0),
                'dar_filled': summary.get('dar_filled', 0),
                'dar_pending': summary.get('dar_pending', 0),
                'count': len(cases_data),
                'results': cases_data,
                'cases': cases_data,
            }, status=status.HTTP_200_OK)

        except exceptions.PermissionDenied as pd:
            raise pd
        except Exception as e:
            logger.exception(f"[DarCasesListView] Database error: {e}")
            return Response(
                {'error': 'Failed to fetch DAR road accident cases.'},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )


class DarSummaryStatsView(APIView):
    """
    Lightweight endpoint returning dynamic DAR Summary Cards:
    - Total DAR
    - DAR Form Filled
    - DAR Form Pending
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request, *args, **kwargs):
        user = request.user
        try:
            from apps.cases.dar_service import RoadAccidentDarService
            from apps.core.tenancy import get_active_tenant_schema, set_tenant_schema

            schema = getattr(request, 'state_schema', None) or get_active_tenant_schema(request)
            if not schema or schema == 'public':
                schema = getattr(user, 'state_schema', None) or 'maharashtra'
            set_tenant_schema(schema)

            can_view_all = (
                getattr(user, 'is_superuser', False)
                or getattr(user, 'is_staff', False)
                or check_dynamic_permission(user, 'district:view_data')
                or check_dynamic_permission(user, 'state:view_all')
            )

            target_station = request.query_params.get('station_name')
            allowed_stations = None

            if not can_view_all:
                user_stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                user_stations = [s for s in user_stations if s]
                if target_station and target_station not in user_stations:
                    raise exceptions.PermissionDenied("You do not have access to view data for this police station.")
                allowed_stations = user_stations

            service = RoadAccidentDarService(
                station_name=target_station,
                allowed_stations=allowed_stations
            )
            summary = service.get_summary_statistics()
            return Response(summary, status=status.HTTP_200_OK)

        except exceptions.PermissionDenied as pd:
            raise pd
        except Exception as e:
            logger.exception(f"[DarSummaryStatsView] Database error: {e}")
            return Response(
                {'error': 'Failed to calculate DAR summary statistics.'},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )


class DarRemindIOView(APIView):
    """
    Action endpoint to send a formal reminder to the assigned Investigating Officer (IO)
    for a pending DAR form. Creates a scoped NotificationRecord and audit entry.
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def post(self, request, pk, *args, **kwargs):
        user = request.user
        try:
            from apps.cases.models import CaseRecord
            from apps.cases.dar_service import RoadAccidentDarService
            from apps.users.models import NotificationRecord
            from apps.core.models import AuditLog
            from apps.core.tenancy import get_active_tenant_schema, set_tenant_schema

            schema = getattr(request, 'state_schema', None) or get_active_tenant_schema(request)
            if not schema or schema == 'public':
                schema = getattr(user, 'state_schema', None) or 'maharashtra'
            set_tenant_schema(schema)

            case = CaseRecord.objects.get(pk=pk)

            eval_res = RoadAccidentDarService.evaluate_case_dar(case)
            target_uid = case.assigned_officer_uid
            officer_name = case.assigned_officer or 'Investigating Officer'

            title = f"Action Required: DAR Form Pending for CR {case.case_number}"
            body = (
                f"Please complete and submit the pending Detailed Accident Report (DAR) form "
                f"for Road Accident case {case.case_number} registered at {case.station_name} immediately."
            )

            # Create notification for IO
            NotificationRecord.objects.create(
                target_user_uid=target_uid or '',
                target_station_name=case.station_name,
                title=title,
                body=body,
                category='reminder',
                registration_uid=str(case.case_number),
                status='pending'
            )

            # Audit trail
            try:
                AuditLog.objects.create(
                    event='dar_reminder_sent',
                    category='case',
                    uid=request.user.pk,
                    user_name=getattr(request.user, 'name', ''),
                    user_role=getattr(request.user, 'role', ''),
                    station_name=getattr(request.user, 'station_name', ''),
                    action_details=f"Sent DAR pending reminder to IO {officer_name} for CR {case.case_number}",
                    metadata={'case_id': str(case.pk), 'assigned_officer_uid': target_uid}
                )
            except Exception as ae:
                logger.warning(f"[DarRemindIOView] AuditLog creation skipped: {ae}")

            return Response({
                'status': 'success',
                'message': f"Reminder successfully sent to Investigating Officer {officer_name} for case {case.case_number}.",
                'case_id': str(case.pk),
                'case_number': case.case_number,
                'io_name': officer_name,
                'io_uid': target_uid,
                'dar_status': eval_res['status'],
            }, status=status.HTTP_200_OK)

        except CaseRecord.DoesNotExist:
            return Response({'error': 'Road accident case not found.'}, status=status.HTTP_404_NOT_FOUND)
        except Exception as e:
            logger.exception(f"[DarRemindIOView] Error sending reminder: {e}")
            return Response(
                {'error': 'Failed to send reminder to IO.'},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )


class IradCasesListView(APIView):
    """
    Dedicated endpoint returning dynamically evaluated Road Accident cases for the IRAD tab.
    Provides:
    - Summary metrics: Total IRAD, IRAD Form Filled, IRAD Form Pending
    - Table columns: Sr. No., CR No., Act and Section, IO Name, Status, Action/Remind to IO
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request, *args, **kwargs):
        user = request.user
        if not user or not user.is_authenticated:
            raise exceptions.NotAuthenticated("Authentication credentials were not provided.")

        try:
            from apps.cases.irad_service import RoadAccidentIradService
            from apps.core.tenancy import get_active_tenant_schema, set_tenant_schema

            # Ensure active tenant schema
            schema = getattr(request, 'state_schema', None) or get_active_tenant_schema(request)
            if not schema or schema == 'public':
                schema = getattr(user, 'state_schema', None) or 'maharashtra'
            set_tenant_schema(schema)

            can_view_all = (
                getattr(user, 'is_superuser', False)
                or getattr(user, 'is_staff', False)
                or check_dynamic_permission(user, 'district:view_data')
                or check_dynamic_permission(user, 'state:view_all')
            )

            target_station = request.query_params.get('station_name')
            status_param = request.query_params.get('status')
            search_param = request.query_params.get('search')
            allowed_stations = None

            if not can_view_all:
                user_stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                user_stations = [s for s in user_stations if s]
                if target_station:
                    if target_station not in user_stations:
                        raise exceptions.PermissionDenied("You do not have access to view data for this police station.")
                else:
                    allowed_stations = user_stations

            service = RoadAccidentIradService(
                station_name=target_station,
                allowed_stations=allowed_stations
            )

            summary, cases_data = service.get_cases_data(
                status_filter=status_param,
                search=search_param
            )

            # Support pagination if requested
            page_param = request.query_params.get('page')
            page_size_param = request.query_params.get('page_size')
            if page_param or page_size_param:
                try:
                    p = max(1, int(page_param or 1))
                    ps = max(1, min(200, int(page_size_param or 20)))
                    start = (p - 1) * ps
                    end = start + ps
                    paginated_cases = cases_data[start:end]
                    return Response({
                        'summary': summary,
                        'stats': summary,
                        'total_irad': summary.get('total_irad', 0),
                        'irad_form_filled': summary.get('irad_filled', 0),
                        'irad_form_pending': summary.get('irad_pending', 0),
                        'irad_filled': summary.get('irad_filled', 0),
                        'irad_pending': summary.get('irad_pending', 0),
                        'total_count': len(cases_data),
                        'page': p,
                        'page_size': ps,
                        'count': len(paginated_cases),
                        'results': paginated_cases,
                        'cases': paginated_cases,
                    }, status=status.HTTP_200_OK)
                except (ValueError, TypeError):
                    pass

            return Response({
                'summary': summary,
                'stats': summary,
                'total_irad': summary.get('total_irad', 0),
                'irad_form_filled': summary.get('irad_filled', 0),
                'irad_form_pending': summary.get('irad_pending', 0),
                'irad_filled': summary.get('irad_filled', 0),
                'irad_pending': summary.get('irad_pending', 0),
                'count': len(cases_data),
                'results': cases_data,
                'cases': cases_data,
            }, status=status.HTTP_200_OK)

        except exceptions.PermissionDenied as pd:
            raise pd
        except Exception as e:
            logger.exception(f"[IradCasesListView] Database error: {e}")
            return Response(
                {'error': 'Failed to fetch IRAD road accident cases.'},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )


class IradSummaryStatsView(APIView):
    """
    Lightweight endpoint returning dynamic IRAD Summary Cards:
    - Total IRAD
    - IRAD Form Filled
    - IRAD Form Pending
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request, *args, **kwargs):
        user = request.user
        try:
            from apps.cases.irad_service import RoadAccidentIradService
            from apps.core.tenancy import get_active_tenant_schema, set_tenant_schema

            schema = getattr(request, 'state_schema', None) or get_active_tenant_schema(request)
            if not schema or schema == 'public':
                schema = getattr(user, 'state_schema', None) or 'maharashtra'
            set_tenant_schema(schema)

            can_view_all = (
                getattr(user, 'is_superuser', False)
                or getattr(user, 'is_staff', False)
                or check_dynamic_permission(user, 'district:view_data')
                or check_dynamic_permission(user, 'state:view_all')
            )

            target_station = request.query_params.get('station_name')
            allowed_stations = None

            if not can_view_all:
                user_stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                user_stations = [s for s in user_stations if s]
                if target_station and target_station not in user_stations:
                    raise exceptions.PermissionDenied("You do not have access to view data for this police station.")
                allowed_stations = user_stations

            service = RoadAccidentIradService(
                station_name=target_station,
                allowed_stations=allowed_stations
            )
            summary = service.get_summary_statistics()
            return Response(summary, status=status.HTTP_200_OK)

        except exceptions.PermissionDenied as pd:
            raise pd
        except Exception as e:
            logger.exception(f"[IradSummaryStatsView] Database error: {e}")
            return Response(
                {'error': 'Failed to calculate IRAD summary statistics.'},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )


class IradRemindIOView(APIView):
    """
    Action endpoint to send a formal reminder to the assigned Investigating Officer (IO)
    for a pending IRAD form. Creates a scoped NotificationRecord and audit entry.
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def post(self, request, pk, *args, **kwargs):
        user = request.user
        try:
            from apps.cases.models import CaseRecord
            from apps.cases.irad_service import RoadAccidentIradService
            from apps.users.models import NotificationRecord
            from apps.core.models import AuditLog
            from apps.core.tenancy import get_active_tenant_schema, set_tenant_schema

            schema = getattr(request, 'state_schema', None) or get_active_tenant_schema(request)
            if not schema or schema == 'public':
                schema = getattr(user, 'state_schema', None) or 'maharashtra'
            set_tenant_schema(schema)

            case = CaseRecord.objects.get(pk=pk)

            eval_res = RoadAccidentIradService.evaluate_case_irad(case)
            target_uid = case.assigned_officer_uid
            officer_name = case.assigned_officer or 'Investigating Officer'

            title = f"Action Required: IRAD Form Pending for CR {case.case_number}"
            body = (
                f"Please complete and submit the pending Integrated Road Accident Database (IRAD) form "
                f"for Road Accident case {case.case_number} registered at {case.station_name} immediately."
            )

            # Create notification for IO
            NotificationRecord.objects.create(
                target_user_uid=target_uid or '',
                target_station_name=case.station_name,
                title=title,
                body=body,
                category='reminder',
                registration_uid=str(case.case_number),
                status='pending'
            )

            # Audit trail
            try:
                AuditLog.objects.create(
                    event='irad_reminder_sent',
                    category='case',
                    uid=request.user.pk,
                    user_name=getattr(request.user, 'name', ''),
                    user_role=getattr(request.user, 'role', ''),
                    station_name=getattr(request.user, 'station_name', ''),
                    action_details=f"Sent IRAD pending reminder to IO {officer_name} for CR {case.case_number}",
                    metadata={'case_id': str(case.pk), 'assigned_officer_uid': target_uid}
                )
            except Exception as ae:
                logger.warning(f"[IradRemindIOView] AuditLog creation skipped: {ae}")

            return Response({
                'status': 'success',
                'message': f"Reminder successfully sent to Investigating Officer {officer_name} for case {case.case_number}.",
                'case_id': str(case.pk),
                'case_number': case.case_number,
                'io_name': officer_name,
                'io_uid': target_uid,
                'irad_status': eval_res['status'],
            }, status=status.HTTP_200_OK)

        except CaseRecord.DoesNotExist:
            return Response({'error': 'Road accident case not found.'}, status=status.HTTP_404_NOT_FOUND)
        except Exception as e:
            logger.exception(f"[IradRemindIOView] Error sending reminder: {e}")
            return Response(
                {'error': 'Failed to send reminder to IO.'},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )


class SummonsWarrantReportView(APIView):
    """
    API endpoint for the Summons and Warrant (समंस वारंट) Monthly Report.
    Calculates dynamic counts and percentages across 3 distinct legal sections:
    1. Summons (समंस)
    2. BW - Bailable Warrant (जमानती वारंट)
    3. NBW - Non-Bailable Warrant (पकड वारंट)

    Metrics per section:
    - Previous Month (मागील)
    - Current Month (चालु माहे)
    - Total (बेरीज)
    - Executed (तामील)
    - Executed % (तामील टक्के)
    - Unserved (अदम)
    - Pending (अखेर)
    """
    permission_classes = [permissions.IsAuthenticated]

    def get(self, request, *args, **kwargs):
        user = request.user
        if not user or not user.is_authenticated:
            raise exceptions.NotAuthenticated("Authentication credentials were not provided.")

        try:
            from apps.cases.warrant_service import SummonsWarrantReportService
            from django.utils import timezone

            now = timezone.now()

            # Parse year and month query parameters
            year_param = request.query_params.get('year')
            month_param = request.query_params.get('month')

            try:
                year = int(year_param) if year_param else now.year
            except (ValueError, TypeError):
                year = now.year

            try:
                month = int(month_param) if month_param else now.month
                if not (1 <= month <= 12):
                    month = now.month
            except (ValueError, TypeError):
                month = now.month

            # Cutoff day or to_date
            cutoff_day = None
            to_date_param = request.query_params.get('to_date') or request.query_params.get('as_of_date')
            cutoff_day_param = request.query_params.get('cutoff_day')
            if cutoff_day_param:
                try:
                    cutoff_day = int(cutoff_day_param)
                except (ValueError, TypeError):
                    cutoff_day = None
            elif to_date_param:
                try:
                    if '-' in to_date_param:
                        parts = to_date_param.split('-')
                        if len(parts) == 3:
                            cutoff_day = int(parts[2])
                    elif '/' in to_date_param:
                        parts = to_date_param.split('/')
                        if len(parts) == 3:
                            cutoff_day = int(parts[0])
                except (ValueError, TypeError):
                    cutoff_day = None

            # Station / District filtering with multi-tenancy & hierarchical jurisdiction access checks
            from apps.authentication.approval_scope import (
                caller_level, STATE, DISTRICT, DIVISION, STATION,
            )
            from apps.stations.models import PoliceStation
            from django.db.models import Q

            level = caller_level(user)
            desig = (getattr(user, 'designation', '') or '').strip().lower()
            role = (getattr(user, 'role_id', '') or '').strip().lower()

            if level < STATE:
                if any(k in desig for k in ['dgp', 'ig', 'dig']) or role in ('super_admin', 'state_super_admin', 'admin'):
                    level = STATE
                elif any(k in desig for k in ['sp', 'cp', 'dcp']) or role in ('district_admin', 'city_admin'):
                    level = max(level, DISTRICT)
                elif any(k in desig for k in ['sdpo', 'acp', 'dy. sp', 'dysp', 'asp']) or role in ('division_admin',):
                    level = max(level, DIVISION)

            user_district = (getattr(user, 'district', None) or '').strip()
            user_division = (getattr(user, 'division_name', None) or getattr(user, 'zone', None) or '').strip()

            target_station = request.query_params.get('station_name')
            target_district = request.query_params.get('district') or request.query_params.get('district_name')
            allowed_stations = None

            if level >= STATE:
                # State leadership / SuperAdmin: can see all stations or filter by requested district
                pass
            elif level == DISTRICT:
                # District leadership: strictly limited to police stations under their district
                target_district = user_district or target_district
                if user_district:
                    dist_qs = PoliceStation.objects.filter(
                        Q(district_name__iexact=user_district) | Q(district__name__iexact=user_district)
                    )
                    dist_stations = list(dist_qs.values_list('station_name', flat=True))
                    if target_station:
                        if dist_stations and target_station not in dist_stations:
                            raise exceptions.PermissionDenied("You do not have access to view data for this police station outside your district.")
                        allowed_stations = [target_station]
                    elif dist_stations:
                        allowed_stations = dist_stations
            elif level == DIVISION:
                # Division head (SDPO / ACP): strictly police stations under their sub-division
                div_stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                div_stations = [s for s in div_stations if s]
                if user_division:
                    div_qs = PoliceStation.objects.filter(
                        Q(zone__iexact=user_division) |
                        (Q(district_name__iexact=user_district) & Q(zone__iexact=user_division))
                    )
                    db_stations = list(div_qs.values_list('station_name', flat=True))
                    div_stations = list(set(div_stations + db_stations))

                if target_station:
                    if target_station not in div_stations:
                        raise exceptions.PermissionDenied("You do not have access to view data for this police station.")
                    allowed_stations = [target_station]
                else:
                    allowed_stations = div_stations
            else:
                # Station level and regular officers (PL level and below): strictly their own assigned station(s)
                user_stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                user_stations = [s for s in user_stations if s]
                if target_station:
                    if target_station not in user_stations:
                        raise exceptions.PermissionDenied("You do not have access to view data for this police station.")
                    allowed_stations = [target_station]
                else:
                    allowed_stations = user_stations

            service = SummonsWarrantReportService(
                station_name=target_station,
                district_name=target_district,
                allowed_stations=allowed_stations
            )
            result = service.get_report(year=year, month=month, cutoff_day=cutoff_day)
            return Response(result, status=status.HTTP_200_OK)

        except exceptions.PermissionDenied as pd:
            raise pd
        except Exception as e:
            logger.exception(f"[SummonsWarrantReportView] Database error: {e}")
            return Response(
                {'error': 'Failed to generate summons warrant report.'},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )


class MonthlyCrimeComparativeView(APIView):
    """
    Police Monthly Crime Comparative Report API View.
    Aggregates dynamic database records across 5 reporting windows:
    - Current Month (REP / DET)
    - Previous Month (REP / DET)
    - Same Month Previous Year (REP / DET)
    - Monthly INC/DEC
    - Current Year YTD (REP / DET)
    - Previous Year YTD (REP / DET)
    - YTD INC/DEC
    Following official Maharashtra & Indian Police crime comparative report format.
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        try:
            from django.utils import timezone
            from apps.cases.comparative_service import MonthlyCrimeComparativeService
            from apps.core.tenancy import get_active_tenant_schema, set_tenant_schema

            # Ensure tenant schema
            schema = get_active_tenant_schema()
            if schema and schema != 'public':
                set_tenant_schema(schema)

            user = request.user
            now = timezone.now()

            # Parse year and month query parameters
            year_param = request.query_params.get('year')
            month_param = request.query_params.get('month')

            try:
                year = int(year_param) if year_param else now.year
            except (ValueError, TypeError):
                year = now.year

            try:
                month = int(month_param) if month_param else now.month
                if not (1 <= month <= 12):
                    month = now.month
            except (ValueError, TypeError):
                month = now.month

            # Cutoff day or to_date
            cutoff_day = None
            to_date_param = request.query_params.get('to_date') or request.query_params.get('as_of_date')
            cutoff_day_param = request.query_params.get('cutoff_day')
            if cutoff_day_param:
                try:
                    cutoff_day = int(cutoff_day_param)
                except (ValueError, TypeError):
                    cutoff_day = None
            elif to_date_param:
                try:
                    if '-' in to_date_param:
                        parts = to_date_param.split('-')
                        if len(parts) == 3:
                            cutoff_day = int(parts[2])
                    elif '/' in to_date_param:
                        parts = to_date_param.split('/')
                        if len(parts) == 3:
                            cutoff_day = int(parts[0])
                except (ValueError, TypeError):
                    cutoff_day = None

            # Station filtering with multi-tenancy access checks
            can_view_all = check_dynamic_permission(user, 'district:view_data') or check_dynamic_permission(user, 'state:view_all')
            target_station = request.query_params.get('station_name')
            allowed_stations = None

            if not can_view_all:
                user_stations = [getattr(user, 'station_name', '')] + (getattr(user, 'additional_stations', []) or [])
                user_stations = [s for s in user_stations if s]
                if target_station:
                    if target_station not in user_stations:
                        raise exceptions.PermissionDenied("You do not have access to view data for this police station.")
                else:
                    allowed_stations = user_stations

            service = MonthlyCrimeComparativeService(
                station_name=target_station,
                allowed_stations=allowed_stations
            )
            result = service.get_comparative_statement(year=year, month=month, cutoff_day=cutoff_day)
            return Response(result, status=status.HTTP_200_OK)

        except exceptions.PermissionDenied as pd:
            raise pd
        except Exception as e:
            logger.exception(f"[MonthlyCrimeComparativeView] Database error: {e}")
            return Response(
                {'error': 'Failed to generate monthly crime comparative report.'},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )
