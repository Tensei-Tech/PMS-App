// lib/screens/admin_panel_screen.dart
// Compact & Space-Optimized State / Division Admin Control Dashboard.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/category_navigation_helper.dart';
import '../utils/police_hierarchy_helper.dart';
import '../widgets/create_sub_admin_dialog.dart';
import 'pending_approvals_screen.dart';
import 'state_admin_hierarchy_screen.dart';
import 'division_admin_hierarchy_screen.dart';
import 'district_admin_hierarchy_screen.dart';
import 'my_station_screen.dart';
import 'station_admin_panel_screen.dart';
import 'state_audit_log_screen.dart';
import 'division_audit_log_screen.dart';
import 'district_audit_log_screen.dart';

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  final ApiService _apiService = ApiService();
  int _pendingCount = 0;
  bool _isLoadingPending = false;

  @override
  void initState() {
    super.initState();
    _fetchPendingCount();
  }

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
    final role = (auth.roleId).toLowerCase();

    // The role decides, as on the server: a city or district admin with
    // designation DG gets their own panel, not the state one.
    final isStateAdmin = PoliceHierarchyHelper.adminLevelOf(
          auth.designation,
          auth.roleId,
        ) ==
        AdminLevel.stateAdmin;

    final isDivAdmin =
        !isStateAdmin && (role == 'division_admin' || role == 'supervisor');
    // A city (commissionerate) admin uses the district admin's panel.
    final isDistrictAdmin = !isStateAdmin &&
        !isDivAdmin &&
        (role == 'district_admin' || role == 'city_admin');
    final isStationAdmin = !isStateAdmin &&
        !isDivAdmin &&
        !isDistrictAdmin &&
        (role == 'station_head' || role == 'station_admin');

    // If caller is Station Head / Station Admin, render Station Command Panel
    if (isStationAdmin) {
      return const StationAdminPanelScreen();
    }

    // Station officers and staff (role officer, PC to PSI, posted at a
    // station) see only their own station's officers and staff.
    if (!isStateAdmin &&
        !isDivAdmin &&
        !isDistrictAdmin &&
        PoliceHierarchyHelper.isStationStaff(auth.roleId) &&
        auth.stationName.trim().isNotEmpty) {
      return const MyStationScreen();
    }

    // A district or city admin creates Division Admins (sub-divisions of
    // their district or city) and Station Heads; a division admin creates
    // Station Heads for its own sub-division.
    final isCityAdmin = role == 'city_admin';
    final unit = isCityAdmin ? 'city' : 'district';
    final unitTitle = isCityAdmin ? 'City' : 'District';

    final headerTitle = isStateAdmin
        ? 'State Command & Control Center'
        : isDivAdmin
            ? 'Division Command & Control Center'
            : '$unitTitle Command & Control Center';

    final headerSubtitle = isStateAdmin
        ? 'Manage registration approvals, sub-admin creation, and state hierarchy directory.'
        : isDivAdmin
            ? 'Manage officer approvals, station head creation, and the police stations of your sub-division.'
            : 'Manage Division Admins, Station Heads and police stations inside your $unit.';

    final createAdminTitle = isStateAdmin
        ? 'Create Sub-Admin (District / City / Division / Station)'
        : isDivAdmin
            ? 'Create Station Head (SHO / PI)'
            : 'Create Division Admin / Station Head';

    final createAdminSubtitle = isStateAdmin
        ? 'Provision District, City and Division Admins, or Station Heads with administrative grants.'
        : isDivAdmin
            ? 'Provision Station Heads (SHO/PI) for police stations in your sub-division.'
            : 'Provision Division Admins (sub-divisions) and Station Heads (SHO/PI) in your $unit.';

    final hierarchyTitle = isStateAdmin
        ? 'State Admin Directory'
        : isDivAdmin
            ? 'Division Directory'
            : '$unitTitle Divisions & Stations';

    final hierarchySubtitle = isStateAdmin
        ? 'View all Divisions, Districts, Cities and Station Heads across the state.'
        : isDivAdmin
            ? 'View your sub-division and its police stations.'
            : 'View the divisions, police stations and Station Heads in your $unit.';

    final panelTitle = isStateAdmin
        ? 'State Admin Panel'
        : isDivAdmin
            ? 'Division Admin Panel'
            : '$unitTitle Admin Panel';

    final isWide = MediaQuery.of(context).size.width >= 760;

    void openPage(Widget page, {VoidCallback? afterPop}) async {
      if (CategoryNavigationHelper.isNavigationLocked) return;
      CategoryNavigationHelper.markNavigated();
      await Navigator.push(context, AppTheme.fadeSlideRoute(page: page));
      afterPop?.call();
    }

    final cards = <Widget>[
      _buildCompactControlCard(
        title: 'Officer Approvals (Pending)',
        subtitle:
            'Review & approve pending officer registration and access requests across jurisdiction.',
        actionLabel: 'Review requests',
        icon: Icons.how_to_reg_rounded,
        color: const Color(0xFFD97706),
        badgeCount: _pendingCount,
        isLoadingBadge: _isLoadingPending,
        stretch: isWide,
        onTap: () => openPage(
          const PendingApprovalsScreen(),
          afterPop: _fetchPendingCount,
        ),
      ),
      _buildCompactControlCard(
        title: createAdminTitle,
        subtitle: createAdminSubtitle,
        actionLabel: 'Create admin',
        icon: Icons.person_add_alt_1_rounded,
        color: AppColors.navyMid,
        stretch: isWide,
        onTap: () => CreateSubAdminDialog.show(context),
      ),
      _buildCompactControlCard(
        title: hierarchyTitle,
        subtitle: hierarchySubtitle,
        actionLabel: 'Browse directory',
        icon: Icons.account_tree_rounded,
        color: const Color(0xFF0F766E),
        stretch: isWide,
        onTap: () => openPage(
          isStateAdmin
              ? const StateAdminHierarchyScreen()
              : isDivAdmin
                  ? const DivisionAdminHierarchyScreen()
                  : const DistrictAdminHierarchyScreen(),
        ),
      ),
      _buildCompactControlCard(
        title: 'Audit Logs & Security Stream',
        subtitle: isStateAdmin
            ? 'View state-wide security events, logins, and system activity with live search.'
            : isDivAdmin
                ? 'View security events and officer actions across your division.'
                : 'View security events and officer actions inside your district.',
        actionLabel: 'Inspect logs',
        icon: Icons.manage_search_rounded,
        color: const Color(0xFF6D28D9),
        stretch: isWide,
        onTap: () => openPage(
          isStateAdmin
              ? const StateAuditLogScreen()
              : isDivAdmin
                  ? const DivisionAuditLogScreen()
                  : const DistrictAuditLogScreen(),
        ),
      ),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.navyDark,
            size: 19,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Text(
          panelTitle,
          style: GoogleFonts.poppins(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.navyDark,
          ),
        ),
        actions: [
          if (isWide) ...[
            OutlinedButton.icon(
              onPressed: _fetchPendingCount,
              icon: const Icon(Icons.refresh_rounded,
                  size: 15, color: AppColors.navyDark),
              label: Text(
                'Refresh',
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyDark,
                ),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
            ),
            const SizedBox(width: 16),
          ] else ...[
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh_rounded,
                  color: AppColors.navyDark, size: 20),
              onPressed: _fetchPendingCount,
            ),
            const SizedBox(width: 4),
          ],
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE2E8F0)),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isWide ? 24 : 14,
          vertical: isWide ? 22 : 14,
        ),
        physics: const BouncingScrollPhysics(),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── COMMAND & CONTROL HERO BANNER ──
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isWide ? 20 : 14,
                    vertical: isWide ? 18 : 14,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.navyDark, AppColors.navyMid],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.navyDark.withValues(alpha: 0.14),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.goldPrimary.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.goldPrimary.withValues(alpha: 0.4),
                            width: 1.2,
                          ),
                        ),
                        child: const Icon(
                          Icons.admin_panel_settings_rounded,
                          color: AppColors.goldLight,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              headerTitle,
                              style: GoogleFonts.poppins(
                                fontSize: isWide ? 15.5 : 13.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              headerSubtitle,
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.85),
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isWide) ...[
                        const SizedBox(width: 16),
                        Material(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => openPage(
                              const PendingApprovalsScreen(),
                              afterPop: _fetchPendingCount,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: _pendingCount > 0
                                          ? AppColors.goldLight
                                          : const Color(0xFF4ADE80),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    _isLoadingPending
                                        ? 'Checking...'
                                        : _pendingCount > 0
                                            ? '$_pendingCount Pending'
                                            : 'All Caught Up',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                Padding(
                  padding: const EdgeInsets.only(left: 2, bottom: 10),
                  child: Text(
                    'ADMINISTRATIVE TOOLS',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF64748B),
                      letterSpacing: 0.7,
                    ),
                  ),
                ),

                if (isWide)
                  Column(
                    children: [
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: cards[0]),
                            const SizedBox(width: 14),
                            Expanded(child: cards[1]),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: cards[2]),
                            const SizedBox(width: 14),
                            Expanded(child: cards[3]),
                          ],
                        ),
                      ),
                    ],
                  )
                else
                  Column(
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        cards[i],
                      ],
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactControlCard({
    required String title,
    required String subtitle,
    required String actionLabel,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    int badgeCount = 0,
    bool isLoadingBadge = false,
    bool stretch = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          hoverColor: const Color(0xFFF8FAFC),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(icon, color: color, size: 21),
                    ),
                    const Spacer(),
                    if (isLoadingBadge)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFFD97706),
                        ),
                      )
                    else if (badgeCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color:
                                const Color(0xFFD97706).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          '$badgeCount pending',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFB45309),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navyDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                    height: 1.4,
                  ),
                ),
                if (stretch) const Spacer(),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      actionLabel,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navyMid,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: AppColors.navyMid,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
