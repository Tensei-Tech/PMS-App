// lib/screens/station_admin_panel_screen.dart
// Dedicated Station Head / SHO Command Center: create officers, approve
// registrations, see every officer created, and open the station audit log.
// Each action is a tile with its icon, an optional count chip and a footer CTA.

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

  /// Small tinted chip on a card: "2 officers", "1 pending".
  Widget _countChip(int count, String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(
            '$count',
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          if (label.isNotEmpty) ...[
            const SizedBox(width: 4),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ]),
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
          'Add officers, approve registrations and keep an eye on everything happening at your station.',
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
                compact: !isWide,
                title: 'Create Officers',
                subtitle: 'Add officers and staff to $stationName.',
                icon: Icons.person_add_alt_1_rounded,
                iconColor: Colors.green.shade700,
                action: 'Add officer',
                shortSubtitle: 'Add new officers and staff',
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
                compact: !isWide,
                title: 'All officers and staff',
                subtitle:
                    'View the officers and staff you created in $stationName.',
                icon: Icons.groups_rounded,
                iconColor: Colors.teal.shade700,
                action: 'View all',
                shortSubtitle: 'Everyone you have created',
                trailingBadge: (_officerCount ?? 0) > 0
                    ? _countChip(
                        _officerCount!,
                        !isWide
                            ? ''
                            : _officerCount == 1
                                ? 'officer'
                                : 'officers',
                        Colors.teal.shade700)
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
                compact: !isWide,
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
                        ? _countChip(_pendingCount, isWide ? 'pending' : '',
                            Colors.amber.shade800)
                        : null,
                action: 'Review requests',
                shortSubtitle: 'Approve or reject registrations',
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
                compact: !isWide,
                title: 'Station Audit Trail & Logs',
                subtitle:
                    'View security events, logins, and officer and staff activity inside $stationName.',
                icon: Icons.manage_search_rounded,
                iconColor: AppColors.cyanDark,
                action: 'Open logs',
                shortSubtitle: 'Security events and logins',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const StationAuditLogScreen(),
                    ),
                  );
                },
              );

              final cards = [
                createCard,
                approvalsCard,
                officersCard,
                auditCard
              ];

              // Phones: one under the other as slim rows, so all four fit on
              // screen without scrolling.
              if (!isWide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      cards[i],
                    ],
                  ],
                );
              }

              // Wide: 2 x 2 grid, cards in a row share one height.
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

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  pair(cards[0], cards[1]),
                  const SizedBox(height: 16),
                  pair(cards[2], cards[3]),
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
    required String action,
    required bool compact,
    required String shortSubtitle,
    Widget? trailingBadge,
    required VoidCallback onTap,
  }) {
    if (compact) {
      return _buildCompactRow(
        title: title,
        subtitle: shortSubtitle,
        icon: icon,
        iconColor: iconColor,
        trailingBadge: trailingBadge,
        onTap: onTap,
      );
    }

    // Wide card: icon + title/description + count on top, a footer with the
    // action on the left and the arrow pinned to the right edge.
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          hoverColor: iconColor.withValues(alpha: 0.03),
          splashColor: iconColor.withValues(alpha: 0.08),
          child: Stack(children: [
            // Colored edge, same as the phone rows.
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 4, color: iconColor),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 18, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: iconColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: iconColor, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                height: 1.3,
                                fontWeight: FontWeight.w700,
                                color: AppColors.navyDark,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontSize: 12.5,
                                color: AppColors.lightSubText,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (trailingBadge != null) ...[
                        const SizedBox(width: 12),
                        trailingBadge,
                      ],
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 10, 14, 10),
                  decoration: const BoxDecoration(
                    color: Color(0xFFFAFBFD),
                    border: Border(top: BorderSide(color: Color(0xFFEEF2F6))),
                  ),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        action,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: iconColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.arrow_forward_rounded,
                          size: 16, color: iconColor),
                    ),
                  ]),
                ),
              ],
            ),
          ]),
        ),
      ),
    );
  }

  /// Phone card: one slim row - icon, title + short line, count, arrow.
  Widget _buildCompactRow({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    Widget? trailingBadge,
    required VoidCallback onTap,
  }) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          splashColor: iconColor.withValues(alpha: 0.08),
          child: Stack(children: [
            // Colored edge so each row keeps its own color.
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 4, color: iconColor),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Row(children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: iconColor, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 13.5,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navyDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: AppColors.lightSubText,
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailingBadge != null) ...[
                  const SizedBox(width: 8),
                  trailingBadge,
                ],
                const SizedBox(width: 8),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.chevron_right_rounded,
                      size: 18, color: iconColor),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
