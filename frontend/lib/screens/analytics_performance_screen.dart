import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../modules/core/models/base_record.dart';
import '../providers/auth_provider.dart';
import '../services/case_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_constants.dart';
import '../utils/case_visibility.dart';
import '../utils/police_hierarchy_helper.dart';
import '../widgets/modern_page_shell.dart';
import '../widgets/send_reminder_dialog.dart';
import 'module_record_detail_screen.dart';

class AnalyticsPerformanceScreen extends StatefulWidget {
  const AnalyticsPerformanceScreen({super.key});

  /// Station staff below the station head (role officer) see only their
  /// own cases here: the ones they created or are the I.O. of. The station
  /// head and senior officers see every case the server sends.
  static List<ModuleRecord> casesFor(
      List<ModuleRecord> records, AuthProvider auth) {
    if (!PoliceHierarchyHelper.isStationStaff(auth.roleId)) return records;
    return CaseVisibility.filterRecords(
      records,
      uid: auth.uid,
      officerName: auth.displayName,
      mode: CaseVisibilityMode.ownCasesOnly,
    );
  }

  @override
  State<AnalyticsPerformanceScreen> createState() =>
      _AnalyticsPerformanceScreenState();
}

class _AnalyticsPerformanceScreenState
    extends State<AnalyticsPerformanceScreen> {
  String _selectedTimeFilter = 'All Time';

  // The station's cases from the Django backend (GET /api/cases/).
  List<ModuleRecord> _records = const [];
  bool _loading = true;
  bool _loadFailed = false;
  String? _loadedStation; // station of the newest load (older ones are dropped)
  String? _requestedStation; // station build() last asked to load

  /// Statuses that count as Disposed; everything else is Pending.
  static const Set<String> disposedStatuses = {
    'disposal',
    'disposed',
    'closed',
    'resolved',
  };

  static bool isDisposed(ModuleRecord r) =>
      disposedStatuses.contains(r.status.trim().toLowerCase());

  Future<void> _load(String station) async {
    _loadedStation = station;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    final records = await CaseService()
        .fetchAllStationCases(station.isNotEmpty ? station : 'ALL');
    if (!mounted || _loadedStation != station) return;
    setState(() {
      _loading = false;
      _loadFailed = records == null;
      _records = AnalyticsPerformanceScreen.casesFor(
          records ?? const [], context.read<AuthProvider>());
    });
  }

  static const List<String> _timeFilters = [
    'All Time',
    'This Month',
    'Last 30 Days',
    'This Year',
  ];

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isSenior = SeniorOfficerRoles.canSwitchLocation(auth.designation) ||
        auth.isSupervisor ||
        auth.isAdmin;

    final activeStation = auth.activeStation;
    // Load on open, and again after Switch Policestation.
    if (_requestedStation != activeStation) {
      _requestedStation = activeStation;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(activeStation);
      });
    }
    final ownOnly = PoliceHierarchyHelper.isStationStaff(auth.roleId);
    final stationSubtitle =
        '${auth.designation.toUpperCase()} ${ownOnly ? 'My cases' : 'Executive Monitoring'} · ${activeStation.isNotEmpty ? activeStation : "City-wide"}';

    return ModernPageShell(
      title: 'Crime Analytics & Performance',
      heroTitle: 'Crime Analytics & Performance',
      heroSubtitle: stationSubtitle,
      heroIcon: Icons.analytics_rounded,
      maxWidth: 1120,
      appBarActions: [
        IconButton(
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh_rounded, color: AppColors.navyDark),
          onPressed: _loading ? null : () => _load(activeStation),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Center(
            child: DropdownButtonHideUnderline(
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: DropdownButton<String>(
                  value: _selectedTimeFilter,
                  isDense: true,
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: AppColors.navyDark,
                  ),
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navyDark,
                  ),
                  dropdownColor: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  items: _timeFilters
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedTimeFilter = v);
                  },
                ),
              ),
            ),
          ),
        ),
      ],
      child: Builder(
        builder: (context) {
          if (_loading) {
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 48),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Center(child: CircularProgressIndicator()),
            );
          }
          if (_loadFailed) {
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(children: [
                const Icon(Icons.cloud_off_rounded,
                    size: 36, color: AppColors.dangerRed),
                const SizedBox(height: 10),
                Text("Couldn't load the station's cases.",
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                        fontSize: 13, color: AppColors.navyDark)),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => _load(activeStation),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Retry'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navyDark,
                    foregroundColor: Colors.white,
                  ),
                ),
              ]),
            );
          }

          final filteredRecords = _filterByTime(_records);

          final totalCases = filteredRecords.length;
          final pendingCases =
              filteredRecords.where((r) => !isDisposed(r)).toList();
          final disposedCases = filteredRecords.where(isDisposed).toList();

          final disposalRate = totalCases > 0
              ? ((disposedCases.length / totalCases) * 100).toStringAsFixed(1)
              : '0.0';

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildKpiRow(
                total: totalCases,
                pending: pendingCases.length,
                disposed: disposedCases.length,
              ),
              const SizedBox(height: 12),
              _buildEfficiencyCard(
                total: totalCases,
                disposed: disposedCases.length,
                rateStr: disposalRate,
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final breakdown = _buildCategoryBreakdown(filteredRecords);
                  final ioSection = _buildIoPerformanceSection(
                    context,
                    pendingCases: pendingCases,
                    isSenior: isSenior,
                  );
                  if (constraints.maxWidth >= 780) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: breakdown),
                        const SizedBox(width: 14),
                        Expanded(child: ioSection),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      breakdown,
                      const SizedBox(height: 12),
                      ioSection,
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
          );
        },
      ),
    );
  }

  List<ModuleRecord> _filterByTime(List<ModuleRecord> records) {
    if (_selectedTimeFilter == 'All Time') return records;

    final now = DateTime.now();
    return records.where((r) {
      final date = r.createdAt;
      if (_selectedTimeFilter == 'This Month') {
        return date.year == now.year && date.month == now.month;
      }
      if (_selectedTimeFilter == 'Last 30 Days') {
        return now.difference(date).inDays <= 30;
      }
      if (_selectedTimeFilter == 'This Year') {
        return date.year == now.year;
      }
      return true;
    }).toList();
  }

  Widget _buildKpiRow({
    required int total,
    required int pending,
    required int disposed,
  }) {
    final tiles = [
      _buildMetricTile(
        label: 'Total Crime',
        value: '$total',
        icon: Icons.folder_special_rounded,
        color: AppColors.navyDark,
        subtitle: 'Registered',
      ),
      _buildMetricTile(
        label: 'Pending',
        value: '$pending',
        icon: Icons.pending_actions_rounded,
        color: AppColors.warningOrange,
        subtitle: 'Under Investigation',
      ),
      _buildMetricTile(
        label: 'Disposed',
        value: '$disposed',
        icon: Icons.check_circle_outline_rounded,
        color: AppColors.successGreen,
        subtitle: 'Chargesheet/Court',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 560) {
          return Row(
            children: [
              Expanded(child: tiles[0]),
              const SizedBox(width: 14),
              Expanded(child: tiles[1]),
              const SizedBox(width: 14),
              Expanded(child: tiles[2]),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tiles[0],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: tiles[1]),
                const SizedBox(width: 10),
                Expanded(child: tiles[2]),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildMetricTile({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: AppColors.lightSubText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEfficiencyCard({
    required int total,
    required int disposed,
    required String rateStr,
  }) {
    final rate = double.tryParse(rateStr) ?? 0.0;
    final hasData = total > 0;
    final color = !hasData
        ? AppColors.navyMid
        : rate >= 70
            ? AppColors.successGreen
            : rate >= 40
                ? AppColors.warningOrange
                : AppColors.dangerRed;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color:
              hasData ? color.withValues(alpha: 0.35) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Disposal & Clearance Rate',
                      style: GoogleFonts.poppins(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navyDark,
                      ),
                    ),
                    Text(
                      '$disposed of $total cases resolved',
                      style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        color: AppColors.lightSubText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$rateStr%',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: hasData ? disposed / total : 0.0,
              minHeight: 8,
              backgroundColor: const Color(0xFFF1F5F9),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBreakdown(List<ModuleRecord> records) {
    final Map<String, int> counts = {};
    for (final r in records) {
      final cat = r.firestoreCategoryDisplayName;
      counts[cat] = (counts[cat] ?? 0) + 1;
    }

    final sortedEntries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.navyMid.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.pie_chart_rounded,
                  size: 18,
                  color: AppColors.navyDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Crime Category Distribution',
                  style: GoogleFonts.poppins(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (sortedEntries.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.bar_chart_rounded,
                    size: 20,
                    color: AppColors.navyMid.withValues(alpha: 0.55),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'No records found for the selected filter.',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppColors.lightSubText,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ...sortedEntries.map((e) {
              final pct = records.isNotEmpty
                  ? (e.value / records.length * 100).toStringAsFixed(1)
                  : '0';
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          e.key,
                          style: GoogleFonts.poppins(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navyDark,
                          ),
                        ),
                        Text(
                          '${e.value} cases ($pct%)',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navyMid,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value:
                            records.isNotEmpty ? e.value / records.length : 0.0,
                        minHeight: 6,
                        backgroundColor: AppColors.lightBg,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.goldPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildIoPerformanceSection(
    BuildContext context, {
    required List<ModuleRecord> pendingCases,
    required bool isSenior,
  }) {
    final Map<String, List<ModuleRecord>> ioCases = {};
    for (final r in pendingCases) {
      final io = r.assignedOfficer.trim().isNotEmpty
          ? r.assignedOfficer.trim()
          : 'Unassigned IO';
      ioCases.putIfAbsent(io, () => []).add(r);
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.navyMid.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.people_alt_rounded,
                  size: 18,
                  color: AppColors.navyDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Investigating Officer (IO) Pendency',
                      style: GoogleFonts.poppins(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navyDark,
                      ),
                    ),
                    Text(
                      'Track workload and issue direct supervision reminders',
                      style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        color: AppColors.lightSubText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (ioCases.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.task_alt_rounded,
                    size: 20,
                    color: AppColors.navyMid.withValues(alpha: 0.55),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'No active pending cases.',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppColors.lightSubText,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ...ioCases.entries.map((entry) {
              final ioName = entry.key;
              final cases = entry.value;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.lightBg,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.lightBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 14,
                          backgroundColor: AppColors.navyMid.withValues(
                            alpha: 0.1,
                          ),
                          child: const Icon(
                            Icons.person_rounded,
                            size: 16,
                            color: AppColors.navyDark,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            ioName,
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navyDark,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.warningOrange.withValues(
                              alpha: 0.15,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${cases.length} Pending',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.warningOrange,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...cases.take(3).map((c) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    AppTheme.fadeSlideRoute(
                                      page: ModuleRecordDetailScreen(record: c),
                                    ),
                                  );
                                },
                                child: Text(
                                  '• ${c.caseNumber.isNotEmpty ? c.caseNumber : c.title}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11.5,
                                    color: AppColors.navyMid,
                                    decoration: TextDecoration.underline,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            if (isSenior)
                              IconButton(
                                icon: const Icon(
                                  Icons.notifications_active_outlined,
                                  size: 18,
                                  color: AppColors.warningOrange,
                                ),
                                tooltip: 'Send Reminder to IO',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 36,
                                  minHeight: 36,
                                ),
                                onPressed: () {
                                  SendReminderDialog.show(context, c);
                                },
                              ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
