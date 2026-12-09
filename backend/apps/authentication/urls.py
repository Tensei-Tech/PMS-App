from django.urls import path
from rest_framework_simplejwt.views import TokenRefreshView
from apps.authentication.views import (
    RegisterView, LoginView, UserPermissionsView, CheckContactExistsView, SendOTPView,
    PendingApprovalsNotificationListView, ApproveRejectOfficerRegistrationView, StationCreatedOfficersView, MyStationStaffView, ChangePasswordView,
    StationOfficerEditView, StationOfficerPasswordView, StationOfficerStatusView, StationOfficerTransferView, CustomTokenRefreshView
)

urlpatterns = [
    path('register/', RegisterView.as_view(), name='register'),
    path('login/', LoginView.as_view(), name='login'),
    path('change-password/', ChangePasswordView.as_view(), name='change-password'),
    path('check-exists/', CheckContactExistsView.as_view(), name='check-exists'),
    path('send-otp/', SendOTPView.as_view(), name='send-otp'),
    path('notifications/pending-approvals/', PendingApprovalsNotificationListView.as_view(), name='pending-approvals'),
    path('my-station/staff/', MyStationStaffView.as_view(), name='my-station-staff'),
    path('officers/created-by-me/', StationCreatedOfficersView.as_view(), name='station-created-officers'),
    path('users/<str:uid>/approve-registration/', ApproveRejectOfficerRegistrationView.as_view(), name='approve-registration'),
    # Aliases for backwards compatibility & frontend route flexibility
    path('officers/notifications/', PendingApprovalsNotificationListView.as_view(), name='officers-notifications-alias'),
    path('officers/approvals/<str:uid>/', ApproveRejectOfficerRegistrationView.as_view(), name='officers-approvals-alias'),
    # A Station Head's actions on an officer of their station (Officer Details);
    # after the fixed officers/... routes above, which officers/<uid>/ would catch
    path('officers/<str:uid>/', StationOfficerEditView.as_view(), name='station-officer-edit'),
    path('officers/<str:uid>/password/', StationOfficerPasswordView.as_view(), name='station-officer-password'),
    path('officers/<str:uid>/status/', StationOfficerStatusView.as_view(), name='station-officer-status'),
    path('officers/<str:uid>/transfer/', StationOfficerTransferView.as_view(), name='station-officer-transfer'),
    path('token/refresh/', CustomTokenRefreshView.as_view(), name='token-refresh'),
    path('me/permissions/', UserPermissionsView.as_view(), name='me-permissions'),
]
