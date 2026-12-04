import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/user_model.dart';
import '../providers/auth_provider.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_constants.dart';
import '../utils/case_visibility.dart';
import '../widgets/modern_page_shell.dart';

/// PI/API screen to grant station-wide dashboard access to junior officers.
class StationAccessGrantsScreen extends StatefulWidget {
  const StationAccessGrantsScreen({super.key});

  @override
  State<StationAccessGrantsScreen> createState() =>
      _StationAccessGrantsScreenState();
}

class _StationAccessGrantsScreenState extends State<StationAccessGrantsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  List<UserModel> _officers = [];
  bool _loading = true;
  String? _loadError;
  final Set<String> _savingUids = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadOfficers());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadOfficers() async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    final station = auth.homeStationName.trim();
    if (station.isEmpty) {
      setState(() {
        _loading = false;
        _officers = [];
        _loadError = 'Your home station is not set on your profile.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final res = await ApiService().get(
          '${ApiConfig.users}station-officers/?station_name=${Uri.encodeComponent(station)}');
      if (!mounted) return;
      if (res.statusCode == 200 && res.data is List) {
        final users = (res.data as List)
            .map((item) => UserModel.fromMap(
                item as Map<String, dynamic>, item['uid'] ?? ''))
            .toList();
        setState(() {
          _officers = users;
          _loading = false;
        });
        return;
      }
    } catch (e) {
      debugPrint('[StationAccessGrantsScreen] Load officers error: $e');
    }

    if (!mounted) return;
    setState(() {
      _officers = [];
      _loading = false;
    });
  }

  List<UserModel> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _officers;
    return _officers
        .where((o) =>
            o.name.toLowerCase().contains(q) ||
            o.designation.toLowerCase().contains(q))
        .toList();
  }

  bool _isGranted(UserModel user) {
    if (!CaseVisibility.designationEligibleForGrant(user.designation)) {
      return true;
    }
    return user.stationCaseViewGranted;
  }

  int get _grantedCount => _officers.where((o) => _isGranted(o)).length;

  Future<void> _toggleGrant(UserModel user, bool value) async {
    if (!CaseVisibility.designationEligibleForGrant(user.designation)) return;
    if (_savingUids.contains(user.uid)) return;

    setState(() => _savingUids.add(user.uid));

    try {
      await ApiService()
          .patch('${ApiConfig.users}${user.uid}/grant-station-access/', data: {
        'station_case_view_granted': value,
      });
      if (!mounted) return;
      setState(() {
        _officers = _officers.map((o) {
          if (o.uid != user.uid) return o;
          return UserModel(
            uid: o.uid,
            name: o.name,
            badgeNumber: o.badgeNumber,
            designation: o.designation,
            email: o.email,
            phone: o.phone,
            stationName: o.stationName,
            stationAddress: o.stationAddress,
            stationLandline: o.stationLandline,
            govtId: o.govtId,
            photoUrl: o.photoUrl,
            role: o.role,
            additionalStations: o.additionalStations,
            accountStatus: o.accountStatus,
            district: o.district,
            stationCaseViewGranted: value,
            createdAt: o.createdAt,
          );
        }).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            value
                ? 'Station-wide access granted to ${user.name}.'
                : 'Station-wide access revoked for ${user.name}.',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: AppColors.successGreen,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save: $e', style: GoogleFonts.poppins()),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _savingUids.remove(user.uid));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isApprover = TransferRequestRoles.isPiOrApi(auth.designation);
    final filtered = _filtered;
    final stationLabel =
        auth.homeStationName.isNotEmpty ? auth.homeStationName : 'Your station';

    return ModernPageShell(
      title: 'Dashboard access grants',
      heroTitle: stationLabel,
      heroSubtitle:
          'Grant station-wide access to case lists, pending reports, monthly summaries, and IO-wise views for officers at your home station.',
      heroIcon: Icons.admin_panel_settings_rounded,
      heroTrailing: isApprover && _officers.isNotEmpty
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
                '$_grantedCount of ${_officers.length} Granted',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            )
          : null,
      appBarActions: [
        if (isApprover && !_loading)
          IconButton(
            tooltip: 'Refresh roster',
            onPressed: _loadOfficers,
            icon: const Icon(Icons.refresh_rounded, color: AppColors.navyDark),
          ),
      ],
      child: !isApprover
          ? _buildCardShell(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: AppColors.navyMid.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.lock_outline_rounded,
                        color: AppColors.navyMid,
                        size: 26,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Only PI or API officers can manage station dashboard access.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        color: AppColors.lightText,
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildCardShell(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 560;
                          final searchField = TextField(
                            controller: _searchCtrl,
                            onChanged: (v) => setState(() => _query = v),
                            style: GoogleFonts.poppins(
                              fontSize: 13.5,
                              color: AppColors.navyDark,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Search by name or rank',
                              hintStyle: GoogleFonts.poppins(
                                fontSize: 13,
                                color: AppColors.lightSubText,
                              ),
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                color: AppColors.navyMid,
                              ),
                              suffixIcon: _query.isNotEmpty
                                  ? IconButton(
                                      tooltip: 'Clear search',
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() => _query = '');
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: AppColors.navyMid,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          );

                          final countPill = Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.navyMid.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _officers.isEmpty
                                  ? '0 Officers'
                                  : '$_grantedCount of ${_officers.length} with station-wide view',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.navyMid,
                              ),
                            ),
                          );

                          if (isWide) {
                            return Row(
                              children: [
                                Expanded(child: searchField),
                                const SizedBox(width: 12),
                                countPill,
                              ],
                            );
                          }

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              searchField,
                              const SizedBox(height: 10),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: countPill,
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_loading)
                  _buildCardShell(
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  )
                else if (_loadError != null)
                  _buildMessageState(_loadError!)
                else if (filtered.isEmpty)
                  _buildEmptyState()
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 720;
                      if (!isWide) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: filtered
                              .map(
                                (officer) => Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _buildOfficerCard(officer),
                                ),
                              )
                              .toList(),
                        );
                      }

                      final rows = <Widget>[];
                      for (var i = 0; i < filtered.length; i += 2) {
                        final left = _buildOfficerCard(filtered[i]);
                        final right = i + 1 < filtered.length
                            ? _buildOfficerCard(filtered[i + 1])
                            : const SizedBox.shrink();
                        rows.add(
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(child: left),
                                  const SizedBox(width: 14),
                                  Expanded(child: right),
                                ],
                              ),
                            ),
                          ),
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: rows,
                      );
                    },
                  ),
              ],
            ),
    );
  }

  Widget _buildOfficerCard(UserModel officer) {
    final eligible =
        CaseVisibility.designationEligibleForGrant(officer.designation);
    return _OfficerGrantCard(
      user: officer,
      granted: _isGranted(officer),
      eligible: eligible,
      saving: _savingUids.contains(officer.uid),
      onChanged: eligible ? (v) => _toggleGrant(officer, v) : null,
    );
  }

  Widget _buildCardShell({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(18),
  }) {
    return Container(
      padding: padding,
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
      child: child,
    );
  }

  Widget _buildMessageState(String message) {
    return _buildCardShell(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.warningOrange.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.info_outline_rounded,
                size: 24,
                color: AppColors.warningOrange,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13.5,
                color: AppColors.lightSubText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return _buildCardShell(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.navyMid.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.people_outline_rounded,
                size: 26,
                color: AppColors.navyMid,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _query.trim().isEmpty
                  ? 'No officers at this station'
                  : 'No officers match "${_query.trim()}"',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.navyDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfficerGrantCard extends StatelessWidget {
  const _OfficerGrantCard({
    required this.user,
    required this.granted,
    required this.eligible,
    required this.saving,
    required this.onChanged,
  });

  final UserModel user;
  final bool granted;
  final bool eligible;
  final bool saving;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.navyMid.withValues(alpha: 0.12),
            child: Text(
              user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                color: AppColors.navyMid,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    color: AppColors.navyDark,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                _DesignationBadge(designation: user.designation),
                if (!eligible) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Station-wide by rank',
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      color: AppColors.lightSubText,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (saving)
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (!eligible)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    size: 13,
                    color: AppColors.navyMid,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Active (Rank)',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navyMid,
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Station-wide',
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    color: AppColors.lightSubText,
                  ),
                ),
                Switch.adaptive(
                  value: granted,
                  activeTrackColor: AppColors.navyMid,
                  activeThumbColor: Colors.white,
                  inactiveThumbColor: Colors.white,
                  inactiveTrackColor: const Color(0xFFCBD5E1),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onChanged: onChanged,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _DesignationBadge extends StatelessWidget {
  const _DesignationBadge({required this.designation});

  final String designation;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.goldPrimary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        designation,
        style: GoogleFonts.poppins(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.navyDark,
        ),
      ),
    );
  }
}
