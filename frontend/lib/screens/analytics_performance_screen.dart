import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../modules/core/models/base_record.dart';
import '../providers/auth_provider.dart';
import '../services/case_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_constants.dart';
import '../utils/translation_helper.dart';
import '../utils/case_visibility.dart';
import '../utils/police_hierarchy_helper.dart';
import '../widgets/modern_page_shell.dart';
import '../widgets/send_reminder_dialog.dart';
import '../widgets/view_case_card.dart';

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
  // Period filter, same Month + Year pickers as the monthly reports.
  // 0 means "All" (all months / all years).
  int _month = 0;
  int _year = 0;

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

  static const List<String> _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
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
        const SizedBox(width: 8),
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
              _buildPeriodBar(context),
              const SizedBox(height: _gap),
              _buildKpiRow(
                total: totalCases,
                pending: pendingCases.length,
                disposed: disposedCases.length,
              ),
              const SizedBox(height: _gap),
              _buildEfficiencyCard(
                total: totalCases,
                disposed: disposedCases.length,
                rateStr: disposalRate,
              ),
              const SizedBox(height: _gap),
              LayoutBuilder(
                builder: (context, constraints) {
                  final breakdown = _buildCategoryBreakdown(filteredRecords);
                  final ioSection = _buildIoPerformanceSection(
                    context,
                    pendingCases: pendingCases,
                    isSenior: isSenior,
                  );
                  if (constraints.maxWidth >= 780) {
                    // Same height side by side, so neither card leaves a
                    // ragged gap under the other.
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: breakdown),
                          const SizedBox(width: _gap),
                          Expanded(child: ioSection),
                        ],
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      breakdown,
                      const SizedBox(height: _gap),
                      ioSection,
                    ],
                  );
                },
              ),
              const SizedBox(height: _gap),
            ],
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------ styling

  static const double _gap = 16;
  static const Color _border = Color(0xFFE2E8F0);
  static const Color _muted = Color(0xFFF8FAFC);
  static const Color _green = Color(0xFF2E7D32);
  static final Color _amber = Colors.orange.shade800;
  static const Color _red = Color(0xFFC62828);

  /// Bar colors for the category list, in rank order.
  static const List<Color> _palette = [
    Color(0xFF3949AB),
    Color(0xFF00897B),
    Color(0xFFF9A825),
    Color(0xFF8E24AA),
    Color(0xFFE64A19),
    Color(0xFF1E88E5),
    Color(0xFF6D4C41),
  ];

  BoxDecoration _cardDecoration({Color? borderColor}) => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor ?? _border),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      );

  Widget _iconBox(IconData icon, Color color, {double size = 40}) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(icon, size: size * 0.5, color: color),
      );

  Widget _sectionHeader({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    Widget? trailing,
  }) =>
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _iconBox(icon, color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: AppColors.lightSubText,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing],
        ],
      );

  Widget _emptyNote(IconData icon, String text) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        decoration: BoxDecoration(
          color: _muted,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Column(children: [
          Icon(icon, size: 28, color: AppColors.navyMid.withValues(alpha: 0.4)),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
                fontSize: 12.5, color: AppColors.lightSubText),
          ),
        ]),
      );

  // ---------------------------------------------------------------- KPIs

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
        color: AppColors.navyAccent,
        subtitle: 'Registered',
      ),
      _buildMetricTile(
        label: 'Pending',
        value: '$pending',
        icon: Icons.pending_actions_rounded,
        color: _amber,
        subtitle: 'Under Investigation',
      ),
      _buildMetricTile(
        label: 'Disposed',
        value: '$disposed',
        icon: Icons.task_alt_rounded,
        color: _green,
        subtitle: 'Chargesheet/Court',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = constraints.maxWidth >= 560 ? _gap : 10.0;
        return Row(
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) SizedBox(width: gap),
              Expanded(child: tiles[i]),
            ],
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
    return LayoutBuilder(builder: (context, c) {
      final compact = c.maxWidth < 200;
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: _cardDecoration(),
        child: Stack(children: [
          // Accent bar on the left edge.
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: Container(width: 4, color: color),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
                compact ? 14 : 20, compact ? 14 : 18, 14, compact ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  if (!compact) ...[
                    _iconBox(icon, color, size: 34),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.lightSubText,
                      ),
                    ),
                  ),
                ]),
                SizedBox(height: compact ? 6 : 12),
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: compact ? 24 : 30,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navyDark,
                  ),
                ),
                const SizedBox(height: 4),
                Row(children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration:
                        BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        color: AppColors.lightSubText,
                      ),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ]),
      );
    });
  }

  // ------------------------------------------------------- disposal rate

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
            ? _green
            : rate >= 40
                ? _amber
                : _red;
    final verdict = !hasData
        ? 'No cases yet'
        : rate >= 70
            ? 'On track'
            : rate >= 40
                ? 'Needs attention'
                : 'Low clearance';

    Widget legend(Color c, String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                  color: c, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 6),
            Text(text,
                style: GoogleFonts.poppins(
                    fontSize: 11.5, color: AppColors.lightSubText)),
          ],
        );

    final disposedFlex = hasData ? disposed : 0;
    final pendingFlex = hasData ? total - disposed : 1;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(),
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 620;

        final headline = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _iconBox(Icons.speed_rounded, color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Disposal & Clearance Rate',
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navyDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$disposed of $total cases resolved',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: AppColors.lightSubText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );

        final figure = Column(
          crossAxisAlignment:
              wide ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(
              '$rateStr%',
              style: GoogleFonts.poppins(
                fontSize: 28,
                height: 1.1,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                verdict,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        );

        // Disposed vs pending as one split bar.
        final bar = ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 10,
            child: Row(children: [
              if (disposedFlex > 0)
                Expanded(flex: disposedFlex, child: Container(color: _green)),
              if (disposedFlex > 0 && pendingFlex > 0) const SizedBox(width: 2),
              if (pendingFlex > 0)
                Expanded(
                  flex: pendingFlex,
                  child: Container(
                    color: hasData
                        ? _amber.withValues(alpha: 0.35)
                        : const Color(0xFFF1F5F9),
                  ),
                ),
            ]),
          ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Expanded(child: headline), figure],
              )
            else ...[
              headline,
              const SizedBox(height: 12),
              figure,
            ],
            const SizedBox(height: 16),
            bar,
            const SizedBox(height: 10),
            Wrap(spacing: 16, runSpacing: 6, children: [
              legend(_green, 'Disposed'),
              legend(_amber.withValues(alpha: 0.5), 'Pending'),
            ]),
          ],
        );
      }),
    );
  }

  // ------------------------------------------------ category distribution

  Widget _buildCategoryBreakdown(List<ModuleRecord> records) {
    final Map<String, int> counts = {};
    for (final r in records) {
      final cat = r.firestoreCategoryDisplayName;
      counts[cat] = (counts[cat] ?? 0) + 1;
    }

    final sortedEntries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sortedEntries.isEmpty ? 1 : sortedEntries.first.value;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            icon: Icons.pie_chart_rounded,
            color: AppColors.navyAccent,
            title: 'Crime Category Distribution',
            subtitle: sortedEntries.isEmpty
                ? 'Cases by category'
                : '${sortedEntries.length} '
                    '${sortedEntries.length == 1 ? 'category' : 'categories'}'
                    ' in this period',
          ),
          const SizedBox(height: 18),
          if (sortedEntries.isEmpty)
            _emptyNote(Icons.bar_chart_rounded,
                'No records found for the selected filter.')
          else
            for (var i = 0; i < sortedEntries.length; i++)
              _categoryRow(
                name: sortedEntries[i].key,
                count: sortedEntries[i].value,
                share: records.isEmpty
                    ? 0
                    : sortedEntries[i].value / records.length,
                // Bars scale to the biggest category so small ones still show.
                fill: sortedEntries[i].value / top,
                color: _palette[i % _palette.length],
                last: i == sortedEntries.length - 1,
              ),
        ],
      ),
    );
  }

  Widget _categoryRow({
    required String name,
    required int count,
    required double share,
    required double fill,
    required Color color,
    required bool last,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyDark,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$count ${count == 1 ? 'case' : 'cases'}',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: AppColors.lightSubText,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              constraints: const BoxConstraints(minWidth: 52),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${(share * 100).toStringAsFixed(1)}%',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: fill,
              minHeight: 8,
              backgroundColor: const Color(0xFFF1F5F9),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------- IO pendency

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
    // Heaviest workload first.
    final entries = ioCases.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    final maxLoad = entries.isEmpty ? 1 : entries.first.value.length;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            icon: Icons.people_alt_rounded,
            color: AppColors.navyAccent,
            title: 'Investigating Officer (IO) Pendency',
            subtitle: 'Track workload and issue direct supervision reminders',
          ),
          const SizedBox(height: 18),
          if (entries.isEmpty)
            _emptyNote(Icons.task_alt_rounded, 'No active pending cases.')
          else
            for (var i = 0; i < entries.length; i++)
              Padding(
                padding:
                    EdgeInsets.only(bottom: i == entries.length - 1 ? 0 : 12),
                child: _ioCard(
                  context,
                  name: entries[i].key,
                  cases: entries[i].value,
                  load: entries[i].value.length / maxLoad,
                  isSenior: isSenior,
                ),
              ),
        ],
      ),
    );
  }

  Widget _ioCard(
    BuildContext context, {
    required String name,
    required List<ModuleRecord> cases,
    required double load,
    required bool isSenior,
  }) {
    final unassigned = name == 'Unassigned IO';
    final initials = unassigned
        ? ''
        : name
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .take(2)
            .map((w) => w[0].toUpperCase())
            .join();
    final shown = cases.take(3).toList();
    final more = cases.length - shown.length;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: unassigned ? _muted : null,
                  border: unassigned ? Border.all(color: _border) : null,
                  gradient: unassigned
                      ? null
                      : const LinearGradient(
                          colors: [AppColors.navyAccent, AppColors.navyMid],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                ),
                child: initials.isEmpty
                    ? Icon(
                        unassigned
                            ? Icons.person_off_outlined
                            : Icons.person_rounded,
                        size: 18,
                        color:
                            unassigned ? AppColors.lightSubText : Colors.white,
                      )
                    : Text(
                        initials,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navyDark,
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Workload relative to the busiest IO.
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: load,
                        minHeight: 5,
                        backgroundColor: const Color(0xFFF1F5F9),
                        valueColor: AlwaysStoppedAnimation<Color>(_amber),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _amber.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${cases.length} Pending',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _amber,
                  ),
                ),
              ),
            ]),
          ),
          for (final c in shown) _caseRow(context, c, isSenior: isSenior),
          if (more > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFEEF2F6))),
              ),
              child: Text(
                '+ $more more pending',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.lightSubText,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _caseRow(BuildContext context, ModuleRecord c,
      {required bool isSenior}) {
    final number = c.caseNumber.isNotEmpty ? c.caseNumber : c.title;
    final detail = c.caseNumber.isNotEmpty && c.title.trim().isNotEmpty
        ? c.title.trim()
        : c.firestoreCategoryDisplayName;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        // Same case view as the Form I-V / Form VI lists.
        onTap: () => openCaseDetail(context, c, readOnly: true),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0xFFEEF2F6))),
          ),
          child: Row(children: [
            _iconBox(Icons.description_outlined, AppColors.navyAccent,
                size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Case $number',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navyDark,
                    ),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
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
            if (isSenior)
              Tooltip(
                message: 'Send Reminder to IO',
                child: Material(
                  color: _amber.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => SendReminderDialog.show(context, c),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.notifications_active_outlined,
                            size: 15, color: _amber),
                        const SizedBox(width: 4),
                        Text(
                          'Remind',
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _amber,
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded,
                size: 20, color: AppColors.lightSubText),
          ]),
        ),
      ),
    );
  }

  List<ModuleRecord> _filterByTime(List<ModuleRecord> records) {
    if (_year == 0 && _month == 0) return records;
    return records.where((r) {
      final date = r.createdAt;
      if (_year != 0 && date.year != _year) return false;
      if (_month != 0 && date.month != _month) return false;
      return true;
    }).toList();
  }

  String _periodLabel(BuildContext context) {
    if (_month == 0 && _year == 0) {
      return TranslationHelper.translate(context, 'All time');
    }
    final m = _month == 0
        ? TranslationHelper.translate(context, 'All months')
        : TranslationHelper.translate(context, _months[_month - 1]);
    return _year == 0 ? m : '$m $_year';
  }

  /// "Period" bar: Month + Year dropdowns, styled like the monthly reports.
  Widget _buildPeriodBar(BuildContext context) {
    Widget box(Widget child) => Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.lightBorder),
          ),
          child: DropdownButtonHideUnderline(child: child),
        );
    TextStyle itemStyle() => GoogleFonts.poppins(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.navyDark,
        );
    const arrow = Icon(Icons.keyboard_arrow_down_rounded,
        size: 18, color: AppColors.navyMid);
    final now = DateTime.now().year;

    final monthDropdown = box(DropdownButton<int>(
      key: const Key('analytics-month'),
      value: _month,
      isDense: true,
      isExpanded: true,
      menuMaxHeight: 300,
      borderRadius: BorderRadius.circular(10),
      icon: arrow,
      items: [
        DropdownMenuItem(
          value: 0,
          child: Text(TranslationHelper.translate(context, 'All months'),
              style: itemStyle()),
        ),
        for (var i = 0; i < 12; i++)
          DropdownMenuItem(
            value: i + 1,
            child: Text(TranslationHelper.translate(context, _months[i]),
                style: itemStyle()),
          ),
      ],
      onChanged: (v) => setState(() {
        _month = v ?? 0;
        // A month on its own means that month of this year.
        if (_month != 0 && _year == 0) _year = now;
      }),
    ));

    final yearDropdown = box(DropdownButton<int>(
      key: const Key('analytics-year'),
      value: _year,
      isDense: true,
      isExpanded: true,
      menuMaxHeight: 300,
      borderRadius: BorderRadius.circular(10),
      icon: arrow,
      items: [
        DropdownMenuItem(
          value: 0,
          child: Text(TranslationHelper.translate(context, 'All years'),
              style: itemStyle()),
        ),
        for (var i = 0; i < 5; i++)
          DropdownMenuItem(
            value: now - i,
            child: Text('${now - i}', style: itemStyle()),
          ),
      ],
      onChanged: (v) => setState(() {
        _year = v ?? 0;
        if (_year == 0) _month = 0;
      }),
    ));

    final filtered = _month != 0 || _year != 0;

    final label = Row(children: [
      _iconBox(Icons.calendar_month_rounded, AppColors.navyAccent, size: 36),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              TranslationHelper.translate(context, 'Period'),
              style: GoogleFonts.poppins(
                fontSize: 11.5,
                color: AppColors.lightSubText,
              ),
            ),
            Text(
              _periodLabel(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.navyDark,
              ),
            ),
          ],
        ),
      ),
    ]);

    final clear = filtered
        ? IconButton(
            tooltip: 'Show all time',
            icon: const Icon(Icons.close_rounded,
                size: 18, color: AppColors.lightSubText),
            onPressed: () => setState(() {
              _month = 0;
              _year = 0;
            }),
          )
        : null;

    Widget controls({required bool expand}) => Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (expand)
              Expanded(flex: 3, child: monthDropdown)
            else
              SizedBox(width: 150, child: monthDropdown),
            const SizedBox(width: 8),
            if (expand)
              Expanded(flex: 2, child: yearDropdown)
            else
              SizedBox(width: 118, child: yearDropdown),
            if (clear != null) ...[const SizedBox(width: 4), clear],
          ],
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: _cardDecoration(),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              label,
              const SizedBox(height: 10),
              controls(expand: true),
            ],
          );
        }
        return Row(children: [Expanded(child: label), controls(expand: false)]);
      }),
    );
  }
}
