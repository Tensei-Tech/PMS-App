// lib/screens/station_admin_panel_screen.dart
// Dedicated Station Head / SHO Command Center (Officer approvals for lower rank station staff).

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/modern_page_shell.dart';
import 'create_officers_screen.dart';
import 'pending_approvals_screen.dart';
import 'station_audit_log_screen.dart';
import 'station_officers_screen.dart';

class StationAdminPanelScreen extends StatefulWidget {
  const StationAdminPanelScreen({super.key});

  @override
  State<StationAdminPanelScreen> createState() =>
      _StationAdminPanelScreenState();
}

class _StationAdminPanelScreenState extends State<StationAdminPanelScreen> {
  final ApiService _apiService = ApiService();
  int _pendingCount = 0;
  bool _isLoadingPending = false;
  int? _officerCount;

  @override
  void initState() {
    super.initState();
    _fetchPendingCount();
    _fetchOfficerCount();
  }

  /// How many officers and staff this Station Head created (All officers and
  /// staff card).
  Future<void> _fetchOfficerCount() async {
    try {
      final res = await _apiService.get(ApiConfig.authStationCreatedOfficers);
      if (!mounted) return;
      if (res.isSuccess && res.data is List) {
        setState(() => _officerCount = (res.data as List).length);
      }
    } catch (_) {}
  }

  Widget _countBadge(int count, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          '$count',
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      );

  Future<void> _fetchPendingCount() async {
    if (!mounted) return;
    setState(() => _isLoadingPending = true);
    try {
      final res = await _apiService.get(ApiConfig.authPendingApprovals);
      if (!mounted) return;
      if (res.isSuccess && res.data is List) {
        setState(() {
          _pendingCount = (res.data as List).length;
          _isLoadingPending = false;
        });
      } else {
        setState(() => _isLoadingPending = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingPending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final stationName =
        auth.stationName.isNotEmpty ? auth.stationName : 'Police Station';

    return ModernPageShell(
      title: 'Station Command Panel',
      heroTitle: stationName,
      heroSubtitle:
          'Review and approve registration requests for Constables, PSIs, and station staff under your command.',
      heroIcon: Icons.local_police_rounded,
      heroTrailing: _pendingCount > 0
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.28),
                ),
              ),
              child: Text(
                '$_pendingCount Pending',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 12),
            child: Text(
              'STATION MANAGEMENT',
              style: GoogleFonts.poppins(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.lightSubText,
                letterSpacing: 0.8,
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 720;
              final createCard = _buildCommandCard(
                title: 'Create Officers',
                subtitle: 'Add officers and staff to $stationName.',
                icon: Icons.person_add_alt_1_rounded,
                iconColor: Colors.green.shade700,
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CreateOfficersScreen(),
                    ),
                  );
                  _fetchOfficerCount();
                },
              );

              final officersCard = _buildCommandCard(
                title: 'All officers and staff',
                subtitle:
                    'View the officers and staff you created in $stationName.',
                icon: Icons.groups_rounded,
                iconColor: Colors.teal.shade700,
                trailingBadge: (_officerCount ?? 0) > 0
                    ? _countBadge(_officerCount!, Colors.teal.shade700)
                    : null,
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const StationOfficersScreen(),
                    ),
                  );
                  _fetchOfficerCount();
                },
              );

              final approvalsCard = _buildCommandCard(
                title: 'Approval pending',
                subtitle:
                    'Approve or reject pending registration requests for officers and staff in $stationName.',
                icon: Icons.how_to_reg_rounded,
                iconColor: Colors.amber.shade800,
                trailingBadge: _isLoadingPending
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.amber.shade800,
                        ),
                      )
                    : _pendingCount > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade800,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '$_pendingCount',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          )
                        : null,
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const PendingApprovalsScreen(),
                    ),
                  );
                  _fetchPendingCount();
                },
              );

              final auditCard = _buildCommandCard(
                title: 'Station Audit Trail & Logs',
                subtitle:
                    'View security events, logins, and officer and staff activity inside $stationName.',
                icon: Icons.manage_search_rounded,
                iconColor: AppColors.cyanDark,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const StationAuditLogScreen(),
                    ),
                  );
                },
              );

              Widget pair(Widget a, Widget b) => IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: a),
                        const SizedBox(width: 16),
                        Expanded(child: b),
                      ],
                    ),
                  );

              if (isWide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    pair(createCard, approvalsCard),
                    const SizedBox(height: 16),
                    pair(officersCard, auditCard),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  createCard,
                  const SizedBox(height: 12),
                  approvalsCard,
                  const SizedBox(height: 12),
                  officersCard,
                  const SizedBox(height: 12),
                  auditCard,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCommandCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    Widget? trailingBadge,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(18),
            // Text starts at the top, so the titles of two cards side by
            // side line up even when one description takes two lines.
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: iconColor, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.navyDark,
                              ),
                            ),
                          ),
                          if (trailingBadge != null) ...[
                            const SizedBox(width: 8),
                            trailingBadge,
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: AppColors.lightSubText,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                const Align(
                  child: Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 14,
                    color: AppColors.lightSubText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
