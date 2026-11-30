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
        icon: Icons.how_to_reg_rounded,
        color: const Color(0xFFD97706),
        badgeCount: _pendingCount,
        isLoadingBadge: _isLoadingPending,
        onTap: () => openPage(
          const PendingApprovalsScreen(),
          afterPop: _fetchPendingCount,
        ),
      ),
      _buildCompactControlCard(
        title: createAdminTitle,
        subtitle: createAdminSubtitle,
        icon: Icons.person_add_alt_1_rounded,
        color: AppColors.navyMid,
        onTap: () => CreateSubAdminDialog.show(context),
      ),
      _buildCompactControlCard(
        title: hierarchyTitle,
        subtitle: hierarchySubtitle,
        icon: Icons.account_tree_rounded,
        color: const Color(0xFF0F766E),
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
        icon: Icons.manage_search_rounded,
        color: const Color(0xFF6D28D9),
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
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE2E8F0)),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isWide ? 24 : 14,
          vertical: isWide ? 20 : 14,
        ),
        physics: const BouncingScrollPhysics(),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── COMMAND & CONTROL HERO BANNER ──
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isWide ? 18 : 14,
                    vertical: isWide ? 16 : 12,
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
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.goldPrimary.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(11),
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
                                fontSize: isWide ? 15 : 13.5,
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
                    ],
                  ),
                ),
                const SizedBox(height: 18),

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
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cardWidth = (constraints.maxWidth - 12) / 2;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final c in cards)
                            SizedBox(width: cardWidth, child: c),
                        ],
                      );
                    },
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
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    int badgeCount = 0,
    bool isLoadingBadge = false,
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.navyDark,
                              ),
                            ),
                          ),
                          if (isLoadingBadge)
                            const SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFFD97706),
                              ),
                            )
                          else if (badgeCount > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFFD97706)
                                      .withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                '$badgeCount pending',
                                style: GoogleFonts.poppins(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFFB45309),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: const Color(0xFF64748B),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: Color(0xFF94A3B8),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
