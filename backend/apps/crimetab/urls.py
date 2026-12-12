from django.urls import path, include
from rest_framework.routers import DefaultRouter
from apps.crimetab.views import (
    CaseCategoryGroupViewSet,
    CaseCategoryViewSet,
    CrimeCaseManageView,
    CaseTransferView,
    TransferredInInboxView,
    AssignTransferredCaseView,
    LocationDivisionsView,
    LocationDistrictsView,
    LocationStationsView,
    ActsView,
    ActSectionsView,
    ActSubsectionsView,
    CasePdfView,
    CaseReportPdfView, MyCasesView,
    FormSchemaView,
    OptionValuesView,
    PreventiveConfigView,
    ModuleListCardView,
)

from apps.cases.views_preventive_reminder import (
    PreventiveRemindersSeenView, PreventiveRemindersView, PreventiveRemindView, PreventiveStatusesView,
    PreventiveListTabsView)
from apps.cases.views import (
    ItssoCasesView,
    ItssoIOWiseView,
    ItssoTimeWiseView,
    ItssoActionView,
    CrimeTypeListView,
    CasesByCrimeTypeView,
    SectionsByCrimeTypeView,
    CreateCaseView,
    PendingCasesView,
    IOWisePendingView,
    TimeWisePendingView,
    DetectedCasesView,
    CaseCountsView,
    IOWiseDetectedView,
    TimeWiseDetectedView,
    UndetectedCasesView,
    UndetectedIOWiseView,
    UndetectedTimeWiseView,
    AbscondedCasesView,
    AbscondedIOWiseView,
    AbscondedTimeWiseView,
    DisposalCaseWiseView,
    TimeWiseDisposalView,
    DesignationWiseDisposalView,
    DisposalCrimeTypeWiseView,
    DisposalRemindIOView,
    DarCasesListView,
    DarSummaryStatsView,
    DarRemindIOView,
    IradCasesListView,
    IradSummaryStatsView,
    IradRemindIOView,
    SummonsWarrantReportView,
    MonthlyCrimeComparativeView,
)

from apps.crimetab.views_rti import (
    RTIListCreateView,
    RTICountsView,
    RTISummaryView,
    RTIConfigView,
    RTIOfficersView,
    RTIDetailView,
    RTIPdfView,
    RTIChartView,
    RTIRemindersView,
    RTIRemindersSeenView,
    RTISendReminderView,
)

from apps.crimetab.views_history_sheeter import (
    HistorySheeterListCreateView,
    HistorySheeterCountsView,
    HistorySheeterConfigView,
    HistorySheeterDetailView,
    HistorySheeterPDFView,
    HistorySheeterChartView,
)

from apps.crimetab.views_mpda import (
    MpdaListCreateView,
    MpdaCountsView,
    MpdaConfigView,
    MpdaOfficersView,
    MpdaDetailView,
    MpdaPDFView,
    MpdaSummaryView,
    MpdaDetentionRemindersView,
    MpdaRemindersSeenView,
    MpdaSendReminderView,
)

from apps.crimetab.views_nc import (
    NcListCreateView,
    NcCountsView,
    NcConfigView,
    NcDetailView,
    NcPdfView,
    NcOfficersView,
)

from apps.crimetab.views_ad import (
    AdListCreateView,
    AdCountsView,
    AdConfigView,
    AdDetailView,
    AdOfficersView,
    AdPdfView,
)

from apps.crimetab.views_accident import (
    RoadAccidentListCreateView,
    RoadAccidentDetailView,
)

router = DefaultRouter()
router.register(r'groups', CaseCategoryGroupViewSet, basename='case-groups')
router.register(r'categories', CaseCategoryViewSet, basename='case-categories')

urlpatterns = [
    # RTI API Endpoints
    path('rti/counts/', RTICountsView.as_view(), name='rti-counts'),
    path('rti/summary/', RTISummaryView.as_view(), name='rti-summary'),
    path('rti/config/', RTIConfigView.as_view(), name='rti-config'),
    path('rti/chart/', RTIChartView.as_view(), name='rti-chart'),
    path('rti/reminders/seen/', RTIRemindersSeenView.as_view(), name='rti-reminders-seen'),
    path('rti/reminders/', RTIRemindersView.as_view(), name='rti-reminders'),
    path('rti/<int:pk>/remind/', RTISendReminderView.as_view(), name='rti-remind'),
    path('rti/officers/', RTIOfficersView.as_view(), name='rti-officers'),
    path('rti/<int:pk>/pdf/', RTIPdfView.as_view(), name='rti-pdf'),
    path('rti/<int:pk>/', RTIDetailView.as_view(), name='rti-detail'),
    path('rti/', RTIListCreateView.as_view(), name='rti-list-create'),

    # History Sheeter Endpoints
    path('history-sheeter/counts/', HistorySheeterCountsView.as_view(), name='history-sheeter-counts'),
    path('history-sheeter/config/', HistorySheeterConfigView.as_view(), name='history-sheeter-config'),
    path('history-sheeter/chart/', HistorySheeterChartView.as_view(), name='history-sheeter-chart'),
    path('history-sheeter/<int:pk>/pdf/', HistorySheeterPDFView.as_view(), name='history-sheeter-pdf'),
    path('history-sheeter/<int:pk>/', HistorySheeterDetailView.as_view(), name='history-sheeter-detail'),
    path('history-sheeter/', HistorySheeterListCreateView.as_view(), name='history-sheeter-list-create'),

    # MPDA Endpoints
    path('mpda/counts/', MpdaCountsView.as_view(), name='mpda-counts'),
    path('mpda/config/', MpdaConfigView.as_view(), name='mpda-config'),
    path('mpda/summary/', MpdaSummaryView.as_view(), name='mpda-summary'),
    path('mpda/reminders/seen/', MpdaRemindersSeenView.as_view(), name='mpda-reminders-seen'),
    path('mpda/reminders/', MpdaDetentionRemindersView.as_view(), name='mpda-reminders'),
    path('mpda/<int:pk>/remind/', MpdaSendReminderView.as_view(), name='mpda-remind'),
    path('mpda/officers/', MpdaOfficersView.as_view(), name='mpda-officers'),
    path('mpda/<int:pk>/pdf/', MpdaPDFView.as_view(), name='mpda-pdf'),
    path('mpda/<int:pk>/', MpdaDetailView.as_view(), name='mpda-detail'),
    path('mpda/', MpdaListCreateView.as_view(), name='mpda-list-create'),

    # N.C. Endpoints (independent module, not cases)
    path('nc/counts/', NcCountsView.as_view(), name='nc-counts'),
    path('nc/config/', NcConfigView.as_view(), name='nc-config'),
    path('nc/officers/', NcOfficersView.as_view(), name='nc-officers'),
    path('nc/<int:pk>/pdf/', NcPdfView.as_view(), name='nc-pdf'),
    path('nc/<int:pk>/', NcDetailView.as_view(), name='nc-detail'),
    path('nc/', NcListCreateView.as_view(), name='nc-list-create'),

    # A.D. Endpoints (Suicide / Other sub-tabs; case records with module_key 'ad')
    path('ad/counts/', AdCountsView.as_view(), name='ad-counts'),
    path('ad/config/', AdConfigView.as_view(), name='ad-config'),
    path('ad/officers/', AdOfficersView.as_view(), name='ad-officers'),
    path('ad/<str:pk>/pdf/', AdPdfView.as_view(), name='ad-pdf'),
    path('ad/<str:pk>/', AdDetailView.as_view(), name='ad-detail'),
    path('ad/', AdListCreateView.as_view(), name='ad-list-create'),

    # Road Accident Endpoints
    path('road-accident/<str:pk>/', RoadAccidentDetailView.as_view(), name='road-accident-detail'),
    path('road-accident/', RoadAccidentListCreateView.as_view(), name='road-accident-list-create'),

    # Preventive dynamic configuration
    path('preventive/config/', PreventiveConfigView.as_view(), name='preventive-config'),
    # The list's Remind button: notify the case's Investigating Officer now
    # The officer's unread Preventive reminders (notification screen, bell badge)
    # Status of each Preventive case from its accused (done / in progress / pending)
    path('preventive/statuses/', PreventiveStatusesView.as_view(), name='preventive-statuses'),
    # Extra tabs of the Preventive list (My Cases / All Cases / Other Preventive)
    path('preventive/list-tabs/', PreventiveListTabsView.as_view(), name='preventive-list-tabs'),
    path('preventive/reminders/seen/', PreventiveRemindersSeenView.as_view(), name='preventive-reminders-seen'),
    path('preventive/reminders/', PreventiveRemindersView.as_view(), name='preventive-reminders'),
    path('preventive/<str:case_id>/remind/', PreventiveRemindView.as_view(), name='preventive-remind'),
    # A module's row-style list card (columns, actions) from module_settings
    path('list-card/<str:module_key>/', ModuleListCardView.as_view(), name='module-list-card'),

    # Options route for dynamic drop-downs & radios (e.g. GET /api/options/<group>/)
    path('options/<str:group>/', OptionValuesView.as_view(), name='option-values-by-group'),
    path('<path:slug>/form-schema/', FormSchemaView.as_view(), name='tab-form-schema'),
    # Case Management specific endpoints
    path('cases/crime-types/', CrimeTypeListView.as_view(), name='crime-type-list'),
    path('cases/crime-types/<path:crime_type>/cases/', CasesByCrimeTypeView.as_view(), name='cases-by-crime-type'),
    path('cases/crime-types/<path:crime_type>/sections/', SectionsByCrimeTypeView.as_view(), name='sections-by-crime-type'),
    path('cases/create/', CreateCaseView.as_view(), name='case-create'),
    path('cases/pending/', PendingCasesView.as_view(), name='pending-cases'),
    path('cases/pending/io-wise/', IOWisePendingView.as_view(), name='pending-io-wise'),
    path('cases/pending/time-wise/', TimeWisePendingView.as_view(), name='pending-time-wise'),
    path('cases/detected/', DetectedCasesView.as_view(), name='detected-cases-alias'),
    path('cases/detected/io-wise/', IOWiseDetectedView.as_view(), name='detected-io-wise'),
    path('cases/detected/time-wise/', TimeWiseDetectedView.as_view(), name='detected-time-wise'),
    path('cases/undetected/', UndetectedCasesView.as_view(), name='undetected-cases'),
    path('cases/undetected/io-wise/', UndetectedIOWiseView.as_view(), name='undetected-io-wise'),
    path('cases/undetected/time-wise/', UndetectedTimeWiseView.as_view(), name='undetected-time-wise'),
    path('cases/absconded/', AbscondedCasesView.as_view(), name='absconded-cases'),
    path('cases/absconded/io-wise/', AbscondedIOWiseView.as_view(), name='absconded-io-wise'),
    path('cases/absconded/time-wise/', AbscondedTimeWiseView.as_view(), name='absconded-time-wise'),
    path('cases/disposal/case-wise/', DisposalCaseWiseView.as_view(), name='disposal-case-wise'),
    path('cases/disposal/time-wise/', TimeWiseDisposalView.as_view(), name='disposal-time-wise'),
    path('cases/disposal/designation-wise/', DesignationWiseDisposalView.as_view(), name='disposal-designation-wise'),
    path('cases/disposal/crime-type-wise/', DisposalCrimeTypeWiseView.as_view(), name='disposal-crime-type-wise'),
    path('cases/disposal/<str:pk>/remind/', DisposalRemindIOView.as_view(), name='cases-disposal-remind'),
    path('cases/disposal/<str:pk>/action/', DisposalRemindIOView.as_view(), name='cases-disposal-action'),
    path('cases/monthly-comparative/', MonthlyCrimeComparativeView.as_view(), name='cases-monthly-comparative'),
    path('cases/summons-warrant/', SummonsWarrantReportView.as_view(), name='cases-summons-warrant-report'),
    path('cases/sam-warrant/', SummonsWarrantReportView.as_view(), name='cases-sam-warrant-report'),
    path('cases/dar/', DarCasesListView.as_view(), name='cases-dar-list'),
    path('cases/dar/cases/', DarCasesListView.as_view(), name='cases-dar-cases-alias'),
    path('cases/dar/stats/', DarSummaryStatsView.as_view(), name='cases-dar-stats'),
    path('cases/dar/<str:pk>/remind/', DarRemindIOView.as_view(), name='cases-dar-remind'),
    path('cases/dar/<str:pk>/action/', DarRemindIOView.as_view(), name='cases-dar-action'),
    path('cases/irad/', IradCasesListView.as_view(), name='cases-irad-list'),
    path('cases/irad/cases/', IradCasesListView.as_view(), name='cases-irad-cases-alias'),
    path('cases/irad/stats/', IradSummaryStatsView.as_view(), name='cases-irad-stats'),
    path('cases/irad/<str:pk>/remind/', IradRemindIOView.as_view(), name='cases-irad-remind'),
    path('cases/irad/<str:pk>/action/', IradRemindIOView.as_view(), name='cases-irad-action'),
    path('monthly-comparative/', MonthlyCrimeComparativeView.as_view(), name='monthly-crime-comparative-crimetab'),
    path('monthly/comparative/', MonthlyCrimeComparativeView.as_view(), name='monthly-comparative-nested'),
    path('summons-warrant/', SummonsWarrantReportView.as_view(), name='summons-warrant-report-crimetab'),
    path('sam-warrant/', SummonsWarrantReportView.as_view(), name='sam-warrant-report-crimetab'),


    # Explicit Action Endpoints for Cases
    path('cases/counts/', CaseCountsView.as_view(), name='case-counts'),
    path('cases/mine/', MyCasesView.as_view(), name='cases-mine'),
    path('cases/transferred-in/', TransferredInInboxView.as_view(), name='cases-transferred-in'),
    path('cases/<str:pk>/transfer/', CaseTransferView.as_view(), name='case-transfer'),
    path('cases/<str:pk>/assign-io/', AssignTransferredCaseView.as_view(), name='case-assign-io'),
    path('cases/<str:pk>/pdf/', CasePdfView.as_view(), name='case-pdf'),
    path('cases/<str:pk>/report-pdf/', CaseReportPdfView.as_view(), name='case-report-pdf'),
    path('cases/<str:pk>/', CrimeCaseManageView.as_view(), name='case-detail-manage'),
    path('cases/', CrimeCaseManageView.as_view(), name='case-create-list'),

    # Reference Data Cascades for Acts & Charges
    path('acts/', ActsView.as_view(), name='acts-list'),
    path('act-sections/', ActSectionsView.as_view(), name='act-sections-list'),
    path('act-subsections/', ActSubsectionsView.as_view(), name='act-subsections-list'),

    # Location Cascades for Transfer & Form Pickers
    path('divisions/', LocationDivisionsView.as_view(), name='location-divisions'),
    path('districts/', LocationDistrictsView.as_view(), name='location-districts'),
    path('stations/', LocationStationsView.as_view(), name='location-stations'),

    # Category Collections (Standalone & Dashboard Tabs)
    path('categories/standalone/', CaseCategoryViewSet.as_view({'get': 'standalone'}), name='category-standalone'),
    path('categories/dashboard-tabs/', CaseCategoryViewSet.as_view({'get': 'dashboard_tabs'}), name='category-dashboard-tabs'),
    path('categories/dashboard-tools/', CaseCategoryViewSet.as_view({'get': 'dashboard_tools'}), name='category-dashboard-tools'),
    path('categories/dashboard-tiles/', CaseCategoryViewSet.as_view({'get': 'dashboard_tiles'}), name='category-dashboard-tiles'),
    path('categories/dashboard-subtabs/', CaseCategoryViewSet.as_view({'get': 'dashboard_subtabs'}), name='category-dashboard-subtabs'),
    path('categories/form-1-5-tabs/', CaseCategoryViewSet.as_view({'get': 'form_1_5_tabs'}), name='category-form-1-5-tabs'),
    path('categories/form-6-tabs/', CaseCategoryViewSet.as_view({'get': 'form_6_tabs'}), name='category-form-6-tabs'),

    # ID-based category routes (first priority)
    path('categories/<int:pk>/form-definition/', CaseCategoryViewSet.as_view({'get': 'form_definition'}), name='category-form-definition-by-id'),
    path('categories/<int:pk>/next-sequence/', CaseCategoryViewSet.as_view({'get': 'next_sequence'}), name='category-next-sequence-by-id'),
    path('categories/<int:pk>/children/', CaseCategoryViewSet.as_view({'get': 'children'}), name='category-children-by-id'),
    path('categories/<int:pk>/counters/', CaseCategoryViewSet.as_view({'get': 'counters'}), name='category-counters-by-id'),
    path('categories/<int:pk>/cases/', CaseCategoryViewSet.as_view({'get': 'cases'}), name='category-cases-by-id'),
    path('categories/<int:pk>/', CaseCategoryViewSet.as_view({'get': 'retrieve'}), name='category-detail-by-id'),

    # Name-based category routes (path-converter for slashes, backwards compatibility)
    path('categories/<path:pk>/form-definition/', CaseCategoryViewSet.as_view({'get': 'form_definition'}), name='category-form-definition-by-name'),
    path('categories/<path:pk>/next-sequence/', CaseCategoryViewSet.as_view({'get': 'next_sequence'}), name='category-next-sequence-by-name'),
    path('categories/<path:pk>/children/', CaseCategoryViewSet.as_view({'get': 'children'}), name='category-children-by-name'),
    path('categories/<path:pk>/counters/', CaseCategoryViewSet.as_view({'get': 'counters'}), name='category-counters-by-name'),
    path('categories/<path:pk>/cases/', CaseCategoryViewSet.as_view({'get': 'cases'}), name='category-cases-by-name'),
    path('categories/<path:pk>/', CaseCategoryViewSet.as_view({'get': 'retrieve'}), name='category-detail-by-name'),

    # Routers for groups, categories
    path('', include(router.urls)),
    path('itsso/cases/', ItssoCasesView.as_view(), name='itsso-cases'),
    path('itsso/io-wise/', ItssoIOWiseView.as_view(), name='itsso-io-wise'),
    path('itsso/time-wise/', ItssoTimeWiseView.as_view(), name='itsso-time-wise'),
    path('itsso/cases/<str:pk>/action/', ItssoActionView.as_view(), name='itsso-action'),
    path('dar/', DarCasesListView.as_view(), name='crimetab-dar-cases-list'),
    path('dar/cases/', DarCasesListView.as_view(), name='crimetab-dar-cases'),
    path('dar/stats/', DarSummaryStatsView.as_view(), name='crimetab-dar-stats'),
    path('dar/<str:pk>/remind/', DarRemindIOView.as_view(), name='crimetab-dar-remind'),
    path('dar/<str:pk>/action/', DarRemindIOView.as_view(), name='crimetab-dar-action'),
    path('irad/', IradCasesListView.as_view(), name='crimetab-irad-cases-list'),
    path('irad/cases/', IradCasesListView.as_view(), name='crimetab-irad-cases'),
    path('irad/stats/', IradSummaryStatsView.as_view(), name='crimetab-irad-stats'),
    path('irad/<str:pk>/remind/', IradRemindIOView.as_view(), name='crimetab-irad-remind'),
    path('irad/<str:pk>/action/', IradRemindIOView.as_view(), name='crimetab-irad-action'),
]

