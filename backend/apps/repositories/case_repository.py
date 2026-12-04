from typing import List, Optional
from django.db import models
from apps.repositories.base import BaseRepository
from apps.cases.models import CaseRecord, is_ad_case_disposed
from apps.core.permissions import check_dynamic_permission


class CaseRepository(BaseRepository[CaseRecord]):
    def __init__(self):
        super().__init__(CaseRecord)

    def get_cases_for_station(self, station_name: str) -> models.QuerySet[CaseRecord]:
        """Fetch all case records for a specific police station."""
        return self.model.objects.filter(station_name=station_name)

    def get_cases_for_stations(self, station_names: List[str]) -> models.QuerySet[CaseRecord]:
        """Fetch case records across multiple police stations."""
        return self.model.objects.filter(station_name__in=station_names)

    def get_assigned_cases_for_officer(self, officer_uid: str, active_only: bool = True) -> models.QuerySet[CaseRecord]:
        """Fetch cases assigned to an officer as Investigating Officer."""
        qs = self.model.objects.filter(assigned_officer_uid=officer_uid)
        disposed_ids = [c.id for c in qs if c.status in ['Closed', 'Disposal', 'Resolved', 'Disposed'] or is_ad_case_disposed(c)]
        if active_only:
            return qs.filter(status__in=['Open', 'Pending', 'Active']).exclude(id__in=disposed_ids)
        return qs.filter(models.Q(id__in=disposed_ids) | models.Q(status__in=['Closed', 'Disposal', 'Resolved', 'Disposed']))

    def can_officer_edit_case(self, user, case_record: CaseRecord) -> bool:
        """Only the officer who created a case edits it, whatever their role."""
        if not user or not getattr(user, 'is_authenticated', False):
            return False
        from apps.crimetab.case_access import can_edit_case
        return can_edit_case(user, case_record)
