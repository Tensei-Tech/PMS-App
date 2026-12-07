import logging

from rest_framework import permissions, status
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.cases import preventive_reminders as R
from apps.core.permissions import HasPermission

logger = logging.getLogger(__name__)


class PreventiveRemindView(APIView):
    """
    POST /api/preventive/<case_id>/remind/ - the list's "Remind" button: notify the case's
    Investigating Officer now (the same notification the scheduled reminders create).
    Every text comes from module_settings preventive / reminder_config.
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def post(self, request, case_id):
        config = R.reminder_config()
        user = request.user
        station = str(getattr(user, 'station_name', '') or '').strip()
        # Only a case the Preventive list shows (the same filter as the list)
        case = R.preventive_cases().filter(pk=case_id).first()
        if case is None or (station and (case.station_name or '').strip().lower() != station.lower()):
            return Response({'error': config.get('not_found_message') or ''},
                            status=status.HTTP_404_NOT_FOUND)
        values = R.values_for(case, R.days_since_registered(case), sender=getattr(user, 'name', ''), config=config)
        if R.preventive_done(case):
            return Response({'error': R.fill(config.get('manual_done_message'), values)},
                            status=status.HTTP_400_BAD_REQUEST)
        targets = [(u, st) for u, st in R.officer_targets(case, config) if u]
        if not targets:
            return Response({'error': R.fill(config.get('manual_no_officer_message'), values)},
                            status=status.HTTP_400_BAD_REQUEST)
        title = R.fill(config.get('manual_title'), values)
        body = R.fill(config.get('manual_message'), values)
        for uid, target_station in targets:
            R.notify(case, uid, title, body, config, target_station)
        try:
            from apps.core.models import AuditLog
            AuditLog.objects.create(
                event='action_taken_on_case', category='case', uid=user.pk,
                user_name=getattr(user, 'name', ''), user_role=getattr(user, 'role', ''),
                station_name=station,
                action_details=R.fill(config.get('audit_message'), values),
                metadata={'case_id': str(case.pk), 'target_uids': [u for u, _ in targets]},
            )
        except Exception:
            logger.exception('[PreventiveRemindView] audit log failed')
        return Response({'status': 'success', 'message': R.fill(config.get('manual_sent_message'), values)},
                        status=status.HTTP_201_CREATED)


class PreventiveRemindersView(APIView):
    """
    GET /api/preventive/reminders/ - the logged-in officer's Preventive reminders (the ones the
    Remind button and the scheduled command created), for the notification screen and the
    bell badge. A reminder stays listed while its case is pending (and for visible_days):
    one line per case, the latest. Reading them only clears the bell ("unread": false); a
    reminder leaves the list when the case's Preventive No. and Date are filled. The label,
    the banner and how often the app asks again (poll_seconds) are module_settings
    preventive / reminder_config.
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        import datetime
        from django.utils import timezone
        from apps.users.models import NotificationRecord
        config = R.reminder_config()
        labels = {'tab': config.get('tab_label') or '', 'banner': config.get('banner') or ''}
        uid = str(getattr(request.user, 'uid', '') or getattr(request.user, 'pk', '') or '').strip()
        results = []
        if uid and config.get('category'):
            since = timezone.now() - datetime.timedelta(days=int(config.get('visible_days') or 30))
            latest, unread = {}, set()
            rows = NotificationRecord.objects.filter(
                category=config['category'], target_user_uid=uid, created_at__gte=since,
            ).order_by('-created_at')
            for r in rows:
                latest.setdefault(r.registration_uid, r)
                if not r.is_read:
                    unread.add(r.registration_uid)
            done = {c.case_number for c in R.preventive_cases().filter(case_number__in=list(latest))
                    if R.preventive_done(c)}
            for key, r in list(latest.items())[:50]:
                if key in done:
                    continue
                results.append({
                    'id': f'preventive-{r.id}', 'kind': 'manual', 'title': r.title, 'message': r.body,
                    'days_left': None, 'due_date': '', 'unread': key in unread,
                    'created_at': r.created_at.isoformat(),
                })
        return Response({'count': len(results), 'labels': labels,
                         'poll_seconds': config.get('poll_seconds') or 0, 'results': results})


class PreventiveRemindersSeenView(APIView):
    """POST /api/preventive/reminders/seen/ - mark the officer's Preventive reminders as read."""
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def post(self, request):
        from apps.users.models import NotificationRecord
        config = R.reminder_config()
        uid = str(getattr(request.user, 'uid', '') or getattr(request.user, 'pk', '') or '').strip()
        updated = 0
        if uid and config.get('category'):
            updated = NotificationRecord.objects.filter(
                category=config['category'], target_user_uid=uid, is_read=False,
            ).update(is_read=True)
        return Response({'updated': updated})


class PreventiveStatusesView(APIView):
    """
    POST /api/preventive/statuses/ {"ids": [...]} - the status of each Preventive case: done when
    every accused has a preventive action, in progress when some have, pending when none have.
    The rule's keys and the labels are module_settings preventive / status_config.
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def post(self, request):
        ids = request.data.get('ids') if isinstance(request.data, dict) else None
        ids = [str(i) for i in ids][:500] if isinstance(ids, list) else []
        config = R.status_config()
        statuses = {}
        if ids:
            for case in R.preventive_cases().filter(pk__in=ids):
                statuses[str(case.pk)] = R.preventive_status(case, config)
        return Response({'statuses': statuses})


class PreventiveListTabsView(APIView):
    """
    GET /api/preventive/list-tabs/ - the Preventive list's extra tabs (My Cases, All Cases, Other
    Preventive) with the ids of the cases each holds for the logged-in officer. The tabs, their
    labels and the rules are module_settings preventive / list_tabs.
    """
    permission_classes = [permissions.IsAuthenticated, HasPermission('case:view')]

    def get(self, request):
        return Response({'tabs': R.list_tab_case_ids(request.user)})
