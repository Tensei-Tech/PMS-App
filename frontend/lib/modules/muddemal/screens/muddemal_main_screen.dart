// ignore_for_file: deprecated_member_use, prefer_const_constructors, use_build_context_synchronously
// lib/modules/muddemal/screens/muddemal_main_screen.dart
// Production-ready Digital Muddemal / Property Management Module.
// Features: CR selection, dynamic multiple properties, backend valuation,
// FSL alerts (7, 15, 30 days), custody chain, disposals, and backend-driven analytics.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../providers/auth_provider.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/translation_helper.dart';
import '../../../utils/app_constants.dart';
import '../../../utils/dynamic_map_pdf.dart';
import '../../../utils/pdf_unicode_fonts.dart';
import '../../../widgets/custom_pdf_preview_dialog.dart';
import '../models/muddemal_visibility.dart';
import '../models/muddemal_models.dart';
import '../providers/muddemal_provider.dart';
import '../widgets/muddemal_property_form_dialog.dart';
import '../widgets/muddemal_property_detail_dialog.dart';
import '../widgets/stolen_recovered_statement.dart';

class MuddemalMainScreen extends StatefulWidget {
  final String? initialCrNumber;
  final String? initialCaseId;

  const MuddemalMainScreen({
    super.key,
    this.initialCrNumber,
    this.initialCaseId,
  });

  @override
  State<MuddemalMainScreen> createState() => _MuddemalMainScreenState();
}

class _MuddemalMainScreenState extends State<MuddemalMainScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String? _selectedCategoryFilter;
  String? _selectedSourceModuleFilter;
  String? _selectedStatusFilter;

  /// The tab picked; empty: the tab that lists everything
  String _statusTab = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final auth = context.read<AuthProvider>();
      final provider = context.read<MuddemalProvider>();

      final station = auth.activeStation.isNotEmpty
          ? auth.activeStation
          : (auth.stationName.isNotEmpty
              ? auth.stationName
              : _t('All Stations'));

      // The statement needs nothing from the other loads
      unawaited(provider.loadStatement(district: ''));
      await provider.loadInitialMetadata(stationName: station);

      if (widget.initialCaseId != null && widget.initialCrNumber != null) {
        await provider.selectCase(
          caseId: widget.initialCaseId!,
          crNumber: widget.initialCrNumber!,
          stationName: station,
        );
      }

      await Future.wait([provider.loadFSLAlerts(), provider.loadDashboards()]);
    });

    _searchCtrl.addListener(() {
      setState(() {
        _searchQuery = _searchCtrl.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    _showEmptyCategories.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MuddemalProvider>();
    // Only what the user may see, so the header and tab counts match the list
    final properties = provider.properties.where(_visibleToUser).toList();

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.navyDark,
            size: 20,
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _t('Muddemal'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.navyDark,
              ),
            ),
            Text(
              '${properties.length} records registered',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: AppColors.lightSubText,
              ),
            ),
          ],
        ),
        actions: [
          if (_canAddProperty(
              context.watch<AuthProvider>(), context.watch<MuddemalProvider>()))
            Padding(
              padding: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
              child: ElevatedButton.icon(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => const MuddemalPropertyFormDialog(),
                  );
                },
                icon: const Icon(Icons.add_rounded,
                    color: Colors.white, size: 16),
                label: Text(
                  TranslationHelper.translate(context, 'Add Property'),
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 0.2,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navyDark,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  shape: const StadiumBorder(),
                  elevation: 3,
                  shadowColor: AppColors.navyDark.withValues(alpha: 0.3),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  AppTheme.fadeSlideRoute(
                    // Analytics & Reports only (FSL Alerts was removed)
                    page: Scaffold(
                      backgroundColor: AppColors.lightBg,
                      appBar: AppBar(
                        backgroundColor: Colors.white,
                        elevation: 0,
                        leading: IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new_rounded,
                              color: AppColors.navyDark, size: 20),
                          onPressed: () => Navigator.pop(context),
                        ),
                        title: Text(
                          _t('Analytics & Reports'),
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navyDark,
                          ),
                        ),
                      ),
                      // A pushed page is not rebuilt with this screen: it
                      // listens itself, so its filters (statement, year)
                      // show their new figures
                      body: ListenableBuilder(
                        listenable: provider,
                        builder: (_, __) => _buildDashboardsTab(provider),
                      ),
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.analytics_outlined,
                  size: 16, color: AppColors.navyDark),
              label: Text(
                _t('Analytics & Reports'),
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyDark,
                ),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.navyDark,
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                shape: const StadiumBorder(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // ── TOP STATUS TABS ROW (Total Cases, Pending, Disposal) ──
          _buildStatusTabs(provider),

          // ── MAIN CONTENT (Records) ───────────────────────────────
          Expanded(
            child: _buildPropertiesTab(provider),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════════
  // TOP STATUS TABS ROW (Total Cases, Pending, Disposal)
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildStatusTabs(MuddemalProvider provider) {
    final tabs = provider.dashboardTabs.map((tab) {
      final count = provider.properties
          .where(_visibleToUser)
          .where((p) => provider.propertyMatchesTab(tab.key, p))
          .length;
      final colorHex = tab.badgeColor.replaceAll('#', '');
      final baseColor = Color(int.tryParse('0xFF$colorHex') ?? 0xFF1976D2);
      return (
        key: tab.key,
        label: tab.label,
        count: count,
        badgeBg: baseColor.withValues(alpha: 0.12),
        badgeFg: baseColor,
      );
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 600;

        Widget buildTabItem(
          ({
            Color badgeBg,
            Color badgeFg,
            int count,
            String key,
            String label,
          }) item, {
          bool expand = false,
        }) {
          final isSelected =
              (_statusTab.isEmpty ? provider.allTabKey : _statusTab) ==
                  item.key;
          final tabContent = Container(
            padding: EdgeInsets.symmetric(
              vertical: 12,
              horizontal: isMobile ? 4 : 12,
            ),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color:
                      isSelected ? const Color(0xFF1976D2) : Colors.transparent,
                  width: 2.5,
                ),
              ),
            ),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    TranslationHelper.translate(context, item.label),
                    style: GoogleFonts.poppins(
                      fontSize: isMobile ? 12.5 : 13.5,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected
                          ? AppColors.navyDark
                          : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: item.badgeBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${item.count}',
                      style: GoogleFonts.poppins(
                        fontSize: isMobile ? 10.5 : 11,
                        fontWeight: FontWeight.w700,
                        color: item.badgeFg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );

          final inkWell = InkWell(
            onTap: () {
              setState(() {
                _statusTab = item.key;
                _pendingRowKey = null;
                if (_tabController.index != 0) {
                  _tabController.animateTo(0);
                }
              });
            },
            hoverColor: Colors.transparent,
            splashColor: AppColors.navyMid.withValues(alpha: 0.08),
            child: tabContent,
          );

          return expand ? Expanded(child: inkWell) : inkWell;
        }

        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
            ),
          ),
          child: Row(
            children: [
              if (isMobile)
                Expanded(
                  child: Row(
                    children:
                        tabs.map((t) => buildTabItem(t, expand: true)).toList(),
                  ),
                )
              else ...[
                const SizedBox(width: 16),
                for (final t in tabs) ...[
                  buildTabItem(t, expand: false),
                  const SizedBox(width: 16),
                ],
                const Spacer(),
              ],
            ],
          ),
        );
      },
    );
  }

  // ═════════════════════════════════════════════════════════════════════════════
  // TAB 1: CENTRALIZED REGISTERS & PROPERTIES LIST
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildPropertiesTab(MuddemalProvider provider) {
    if (provider.isLoading && provider.properties.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    // Filter properties client-side based on active filter dropdowns, tab & search
    final visible = provider.properties.where(_visibleToUser).toList();
    final pendingRows = _pendingRows(provider);
    final pendingRow = provider.tabCategory(_statusTab) == 'pending'
        ? pendingRows.where((r) => r.key == _pendingRowKey).firstOrNull
        : null;

    final properties = visible.where((p) {
      // 1. Dynamic database-configured Status Tab filter; a number picked in
      // the Pending table lists those properties instead (Destroyed is not
      // a pending status)
      if (pendingRow != null) {
        if (!pendingRow.matches(p)) return false;
      } else if (!provider.propertyMatchesTab(_statusTab, p)) {
        return false;
      }

      // 2. Search query filter
      if (_searchQuery.isNotEmpty) {
        final matchDesc = p.description.toLowerCase().contains(_searchQuery);
        final matchUid = p.propertyUid.toLowerCase().contains(_searchQuery);
        final matchCr = p.crNumber.toLowerCase().contains(_searchQuery);
        final matchDisplayCr =
            p.displayCrNumber.toLowerCase().contains(_searchQuery);
        final matchFrom = p.seizedFrom.toLowerCase().contains(_searchQuery);
        final matchOwner = p.ownerName.toLowerCase().contains(_searchQuery);
        final matchCat = p.categoryName.toLowerCase().contains(_searchQuery);
        final matchModule =
            p.sourceModuleDisplayName.toLowerCase().contains(_searchQuery) ||
                p.sourceModule.toLowerCase().contains(_searchQuery);
        if (!matchDesc &&
            !matchUid &&
            !matchCr &&
            !matchDisplayCr &&
            !matchFrom &&
            !matchOwner &&
            !matchCat &&
            !matchModule) {
          return false;
        }
      }

      // 3. Category filter dropdown
      if (_selectedCategoryFilter != null &&
          _selectedCategoryFilter!.isNotEmpty) {
        if (p.categoryCode != _selectedCategoryFilter) return false;
      }

      // 4. Status filter dropdown
      if (_selectedStatusFilter != null && _selectedStatusFilter!.isNotEmpty) {
        if (p.propertyStatus != _selectedStatusFilter) return false;
      }

      // 5. Source module filter
      if (_selectedSourceModuleFilter != null &&
          _selectedSourceModuleFilter!.isNotEmpty &&
          _selectedSourceModuleFilter!.toLowerCase() != 'all') {
        if (p.sourceModule.toLowerCase() !=
            _selectedSourceModuleFilter!.toLowerCase()) {
          return false;
        }
      }

      return true;
    }).toList();

    final hasFilters = _searchQuery.isNotEmpty ||
        _selectedCategoryFilter != null ||
        _selectedStatusFilter != null ||
        _selectedSourceModuleFilter != null ||
        !provider.isAllTab(_statusTab);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── TOP METRIC / VALUATION CARDS ROW (Matching Image 1) ────
        _buildValuationCards(provider, properties),

        // ── TOOLBAR (Search + Notch Dropdowns - Matching Image 2) ──
        _buildToolbar(provider, properties.length, visible.length),

        // ── PROPERTIES LIST / EMPTY STATE ──────────────────────────
        // On the Pending tab the Pending table is the list's first item,
        // so it scrolls away with the properties
        Expanded(child: () {
          final showTable = provider.tabCategory(_statusTab) == 'pending' &&
              pendingRows.isNotEmpty;
          final empty = _buildEmptyState(
            hasFilters: hasFilters,
            onReset: () {
              setState(() {
                _searchCtrl.clear();
                _searchQuery = '';
                _selectedCategoryFilter = null;
                _selectedStatusFilter = null;
                _selectedSourceModuleFilter = null;
                _statusTab = provider.allTabKey;
                _pendingRowKey = null;
              });
            },
          );
          if (properties.isEmpty && !showTable) return empty;
          const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 2);
          if (properties.isEmpty) {
            return ListView(
              padding: padding,
              children: [
                _buildPendingTable(pendingRows, visible),
                SizedBox(height: 320, child: empty),
              ],
            );
          }
          final offset = showTable ? 1 : 0;
          return ListView.builder(
            padding: padding,
            itemCount: properties.length + offset,
            itemBuilder: (context, i) {
              if (i < offset) return _buildPendingTable(pendingRows, visible);
              return _buildPropertyCaseCard(
                  properties[i - offset], i - offset + 1);
            },
          );
        }()),
      ],
    );
  }

  /// Whether the user may see this property, by the police station
  /// hierarchy: own cases only for PC to ASI, the station for PSI and above
  bool _visibleToUser(MuddemalPropertyItem p) =>
      MuddemalVisibility.property(context.read<AuthProvider>(), p);

  // ═════════════════════════════════════════════════════════════════════════════
  // PENDING TABLE (Pending tab): what still waits, by kind, with a total
  // ═════════════════════════════════════════════════════════════════════════════

  /// The Pending table row whose number was tapped; its properties are listed
  String? _pendingRowKey;

  /// The table's rows: the `pending_table` config ([{key, label, statuses,
  /// case_fsl_ca_not_sent, case_in_court}]) when set up, else these, by
  /// property status. Of the properties still held, Court order pending
  /// also counts those whose case is filed in court (has a CC/ST number),
  /// and FSL report pending those whose case does not have the case form's
  /// "FSL / CA Send" ticked. Destroyed (an `otherwise` row) also counts
  /// every property still held that none of the rows before it counts.
  /// Each property in one row only: the first row of the table it fits,
  /// so the rows add up to the properties counted
  /// A row marked `first` (Destroyed, by the case's destroyed date) goes
  /// before the others, wherever the table shows it.
  List<_PendingRow> _pendingRows(MuddemalProvider provider) {
    final rules = _pendingRowRules(provider);
    final first = rules.where((r) => r.first).toList();
    final rows = <_PendingRow>[];
    final chained = <_PendingRow>[];
    for (final r in rules) {
      if (r.first) {
        rows.add(r);
      } else {
        final row = r.after([...first, ...chained]);
        chained.add(row);
        rows.add(row);
      }
    }
    return rows;
  }

  /// The rows of the server's pending_table setting, in order. A row
  /// counts its statuses ('status_roles', names from the status rules, or
  /// 'statuses') plus held property that fits any of its flags:
  /// case_in_court (a CC/ST number), case_fsl_ca_not_sent (no "FSL / CA
  /// Send" tick), case_destroyed (a destroyed date on the case form; such a
  /// row is counted before the others) and otherwise (in none of the rows
  /// before it).
  List<_PendingRow> _pendingRowRules(MuddemalProvider provider) {
    bool held(MuddemalPropertyItem p) =>
        !provider.isDisposalStatus(p.propertyStatus);
    final raw = provider.configs['pending_table'];
    final rows = <_PendingRow>[];
    for (final r in raw is List ? raw.whereType<Map>() : const <Map>[]) {
      final before = List<_PendingRow>.of(rows);
      final checks = <bool Function(MuddemalPropertyItem)>[
        if (r['case_in_court'] == true) (p) => p.caseInCourt,
        if (r['case_fsl_ca_not_sent'] == true) (p) => !p.caseFslCaSent,
        if (r['case_destroyed'] == true) (p) => p.caseDestroyed,
        if (r['otherwise'] == true) (p) => !before.any((b) => b.fits(p)),
      ];
      rows.add(_PendingRow(
        key: '${r['key'] ?? r['label']}',
        label: '${r['label'] ?? r['key']}',
        statuses: [
          for (final role in r['status_roles'] is List
              ? r['status_roles'] as List
              : const [])
            provider.statusName('$role'),
          for (final s
              in r['statuses'] is List ? r['statuses'] as List : const [])
            '$s',
        ].where((s) => s.isNotEmpty).toList(),
        first: r['case_destroyed'] == true,
        alsoCounts:
            checks.isEmpty ? null : (p) => held(p) && checks.any((c) => c(p)),
      ));
    }
    return rows;
  }

  Widget _buildPendingTable(
      List<_PendingRow> rows, List<MuddemalPropertyItem> visible) {
    final counts = [for (final r in rows) visible.where(r.matches).length];
    // The sum of the rows: each property sits in one row only
    final total = counts.fold<int>(0, (s, n) => s + n);
    const border = BorderSide(color: AppColors.lightBorder);
    const headBg = Color(0xFFF1F5F9);

    Widget cell(Widget child,
            {Alignment align = Alignment.centerLeft, Color? bg}) =>
        Container(
          color: bg,
          alignment: align,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: child,
        );
    TextStyle text({bool bold = false, Color? color}) => GoogleFonts.poppins(
          fontSize: 12.5,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          color: color ?? AppColors.navyDark,
        );
    TableRow line(List<Widget> cells, {Color? bg}) => TableRow(
          decoration: BoxDecoration(color: bg),
          children: cells,
        );

    return Container(
      // In the property list, which has its own side padding
      margin: const EdgeInsets.only(top: 4, bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            const Icon(Icons.hourglass_empty_rounded,
                size: 18, color: AppColors.navyMid),
            const SizedBox(width: 6),
            Text(_t('Pending Muddemal'), style: text(bold: true)),
          ]),
          const SizedBox(height: 10),
          Table(
            border: const TableBorder(
              top: border,
              bottom: border,
              left: border,
              right: border,
              horizontalInside: border,
              verticalInside: border,
            ),
            columnWidths: const {
              0: FixedColumnWidth(64),
              1: FlexColumnWidth(),
              2: FixedColumnWidth(96),
            },
            children: [
              line([
                cell(
                    Text(_t('Sr. No'),
                        style: text(bold: true, color: AppColors.lightSubText)),
                    align: Alignment.center),
                cell(Text(_t('Particular'),
                    style: text(bold: true, color: AppColors.lightSubText))),
                cell(
                    Text(_t('No.'),
                        style: text(bold: true, color: AppColors.lightSubText)),
                    align: Alignment.center),
              ], bg: headBg),
              for (var i = 0; i < rows.length; i++)
                line([
                  cell(Text('${i + 1}', style: text()),
                      align: Alignment.center),
                  cell(Text(rows[i].label, style: text())),
                  cell(
                    InkWell(
                      onTap: counts[i] == 0
                          ? null
                          : () => setState(() => _pendingRowKey =
                              _pendingRowKey == rows[i].key
                                  ? null
                                  : rows[i].key),
                      child: Text(
                        '${counts[i]}',
                        style: text(
                                bold: true,
                                color: counts[i] == 0
                                    ? AppColors.lightSubText
                                    : AppColors.infoBlue)
                            .copyWith(
                                decoration: counts[i] == 0
                                    ? null
                                    : TextDecoration.underline),
                      ),
                    ),
                    align: Alignment.center,
                  ),
                ],
                    bg: _pendingRowKey == rows[i].key
                        ? AppColors.navyMid.withValues(alpha: 0.06)
                        : null),
              line([
                cell(const SizedBox()),
                cell(Text(_t('Total'), style: text(bold: true))),
                cell(Text('$total', style: text(bold: true)),
                    align: Alignment.center),
              ], bg: headBg),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _pendingRowKey == null
                ? _t('Tap a number to list those properties.')
                : 'Showing ${rows.where((r) => r.key == _pendingRowKey).firstOrNull?.label.toLowerCase() ?? ''}. Tap the number again to show all pending.',
            style: GoogleFonts.poppins(
                fontSize: 11.5, color: AppColors.lightSubText),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════════
  // TOP VALUATION / METRIC CARDS ROW (Exact Match to Image 1)
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildValuationCards(
      MuddemalProvider provider, List<MuddemalPropertyItem> currentList) {
    double stolen = 0;
    double recovered = 0;
    double seized = 0;
    int inCustodyCount = 0;

    final vals = provider.liveValuations;
    final bool hasActiveFilters = _searchQuery.isNotEmpty ||
        _selectedCategoryFilter != null ||
        _selectedStatusFilter != null ||
        _selectedSourceModuleFilter != null ||
        !provider.isAllTab(_statusTab);

    // The server's totals cover every property; use them only when the
    // user sees all of them
    final seesAll = currentList.length == provider.properties.length;
    if (!hasActiveFilters && seesAll && vals.isNotEmpty) {
      stolen = (vals['total_stolen_value'] is num)
          ? (vals['total_stolen_value'] as num).toDouble()
          : 0.0;
      recovered = (vals['recovered_property_value'] is num)
          ? (vals['recovered_property_value'] as num).toDouble()
          : 0.0;
      seized = (vals['total_seized_property_value'] is num)
          ? (vals['total_seized_property_value'] as num).toDouble()
          : 0.0;
      inCustodyCount = provider.inMuddemalRoomCount;
    } else {
      for (final p in currentList) {
        final isStolen = provider.isStolenProperty(p);
        if (isStolen) {
          stolen += p.totalItemValue;
          if (provider.isRecoveredProperty(p)) {
            recovered += p.totalItemValue;
          }
        } else {
          seized += p.totalItemValue;
        }
        if (provider.isInMuddemalRoom(p)) {
          inCustodyCount++;
        }
      }
    }

    final nf = NumberFormat('#,##,###');

    final card1 = _buildMetricCard(
      title: _t('Total Seized Value'),
      value: '₹${nf.format(seized.round())}',
      icon: Icons.inventory_2_outlined,
      iconColor: AppColors.navyDark,
      iconContainerBg: const Color(0xFFF1F5F9),
      cardBg: Colors.white,
      cardBorder: const Color(0xFFE2E8F0),
    );

    final card3 = _buildMetricCard(
      title: _t('Stolen vs Recovered'),
      value: '₹${nf.format(stolen.round())} / ₹${nf.format(recovered.round())}',
      icon: Icons.mobile_friendly_rounded,
      iconColor: AppColors.navyDark,
      iconContainerBg: const Color(0xFFF1F5F9),
      cardBg: Colors.white,
      cardBorder: const Color(0xFFE2E8F0),
    );

    final card4 = _buildMetricCard(
      title: _t('In Custody (मालखाना)'),
      value: '$inCustodyCount ${_t('Properties')}',
      icon: Icons.warehouse_outlined,
      iconColor: AppColors.navyDark,
      iconContainerBg: const Color(0xFFF1F5F9),
      cardBg: Colors.white,
      cardBorder: const Color(0xFFE2E8F0),
    );

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border:
            Border(bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.0)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 850;
          if (isWide) {
            return Row(
              children: [
                Expanded(child: card1),
                const SizedBox(width: 12),
                Expanded(child: card3),
                const SizedBox(width: 12),
                Expanded(child: card4),
              ],
            );
          }
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                card1,
                const SizedBox(width: 12),
                card3,
                const SizedBox(width: 12),
                card4,
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color iconColor,
    required Color iconContainerBg,
    required Color cardBg,
    required Color cardBorder,
  }) {
    return Container(
      height: 58,
      constraints: const BoxConstraints(minWidth: 210),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cardBorder, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconContainerBg,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  TranslationHelper.translate(context, title),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════════
  // DYNAMIC BACKEND-DRIVEN FILTER TOOLBAR (Exact Match to Image 2)
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildToolbar(
      MuddemalProvider provider, int displayCount, int totalCount) {
    final categories = provider.categories;
    final sourceModules = provider.sourceModules;
    final statuses = provider.propertyStatusOptions;

    if ((sourceModules.isEmpty || statuses.isEmpty) && !provider.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        provider.ensureConfigsLoaded();
      });
    }

    final hasFilters = _searchQuery.isNotEmpty ||
        _selectedCategoryFilter != null ||
        _selectedStatusFilter != null ||
        _selectedSourceModuleFilter != null;

    final searchWidget = SizedBox(
      height: 38,
      child: TextField(
        controller: _searchCtrl,
        style: GoogleFonts.poppins(fontSize: 13.0, color: AppColors.navyDark),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          hintText: TranslationHelper.translate(context, 'Search...'),
          hintStyle: GoogleFonts.poppins(
            fontSize: 12,
            color: AppColors.lightSubText.withValues(alpha: 0.7),
          ),
          prefixIcon: const Icon(Icons.search_rounded,
              size: 18, color: AppColors.navyMid),
          suffixIcon: _searchCtrl.text.isNotEmpty
              ? InkWell(
                  onTap: () => _searchCtrl.clear(),
                  child: const Icon(Icons.close_rounded,
                      size: 16, color: AppColors.lightSubText),
                )
              : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: AppColors.navyMid, width: 1.5),
          ),
        ),
      ),
    );

    final sourceModuleWidget = _buildNotchDropdown<String?>(
      label: provider.sourceModuleLabel,
      icon: Icons.hub_outlined,
      value: _selectedSourceModuleFilter,
      isActive: _selectedSourceModuleFilter != null,
      width: 215,
      menuWidth: 320,
      selectedItemBuilder: (context) {
        return [
          Row(
            children: [
              const Icon(Icons.hub_outlined,
                  size: 16, color: Color(0xFF1E3A8A)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  TranslationHelper.translate(
                      context, provider.allSourceModulesLabel),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          ...sourceModules.where((m) => m['code'] != 'all').map((m) {
            final code = m['code']?.toString() ?? '';
            final name = m['display_name']?.toString() ?? code;
            return Row(
              children: [
                const Icon(Icons.hub_outlined,
                    size: 16, color: Color(0xFF1E3A8A)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                ),
              ],
            );
          }),
        ];
      },
      items: [
        DropdownMenuItem<String?>(
          value: null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.hub_outlined,
                  size: 16, color: Color(0xFF1E3A8A)),
              const SizedBox(width: 8),
              Text(
                TranslationHelper.translate(
                    context, provider.allSourceModulesLabel),
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
        ...sourceModules.where((m) => m['code'] != 'all').map((m) {
          final code = m['code']?.toString() ?? '';
          final name = m['display_name']?.toString() ?? code;
          return DropdownMenuItem<String?>(
            value: code,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.hub_outlined,
                    size: 16, color: Color(0xFF1E3A8A)),
                const SizedBox(width: 8),
                Text(
                  name,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
      onChanged: (val) {
        setState(() => _selectedSourceModuleFilter = val);
      },
    );

    final categoryWidget = _buildNotchDropdown<String?>(
      label: provider.propertyCategoryLabel,
      icon: Icons.category_rounded,
      value: _selectedCategoryFilter,
      isActive: true, // Deep navy outline border matching Image 2
      activeBorderColor: const Color(0xFF1E3A8A),
      width: 240,
      menuWidth: 360,
      selectedItemBuilder: (context) {
        return [
          Row(
            children: [
              const Icon(Icons.category_rounded,
                  size: 16, color: Color(0xFF1E3A8A)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${provider.allCategoriesLabel} (${categories.length})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          ...categories.map((cat) {
            return Row(
              children: [
                const Icon(Icons.category_rounded,
                    size: 16, color: Color(0xFF1E3A8A)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    cat.categoryName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                ),
              ],
            );
          }),
        ];
      },
      items: [
        DropdownMenuItem<String?>(
          value: null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.category_rounded,
                  size: 16, color: Color(0xFF1E3A8A)),
              const SizedBox(width: 8),
              Text(
                '${provider.allCategoriesLabel} (${categories.length})',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
        ...categories.map((cat) {
          return DropdownMenuItem<String?>(
            value: cat.categoryCode,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.category_rounded,
                    size: 16, color: Color(0xFF1E3A8A)),
                const SizedBox(width: 8),
                Text(
                  cat.categoryName,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
      onChanged: (val) {
        setState(() => _selectedCategoryFilter = val);
      },
    );

    final statusWidget = _buildNotchDropdown<String?>(
      label: provider.propertyStatusLabel,
      icon: Icons.shield_outlined,
      value: _selectedStatusFilter,
      isActive: _selectedStatusFilter != null,
      width: 200,
      menuWidth: 300,
      selectedItemBuilder: (context) {
        return [
          Row(
            children: [
              const Icon(Icons.shield_outlined,
                  size: 16, color: Color(0xFF0284C7)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  TranslationHelper.translate(
                      context, provider.allStatusesLabel),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          ...statuses.map((s) {
            final code = s['code'] ?? '';
            final label = s['label'] ?? code;
            return Row(
              children: [
                const Icon(Icons.shield_outlined,
                    size: 16, color: Color(0xFF0284C7)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                ),
              ],
            );
          }),
        ];
      },
      items: [
        DropdownMenuItem<String?>(
          value: null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.shield_outlined,
                  size: 16, color: Color(0xFF0284C7)),
              const SizedBox(width: 8),
              Text(
                TranslationHelper.translate(context, provider.allStatusesLabel),
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
        ...statuses.map((s) {
          final code = s['code'] ?? '';
          final label = s['label'] ?? code;
          return DropdownMenuItem<String?>(
            value: code,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.shield_outlined,
                    size: 16, color: Color(0xFF0284C7)),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
      onChanged: (val) {
        setState(() => _selectedStatusFilter = val);
      },
    );

    final clearFiltersWidget = hasFilters
        ? InkWell(
            onTap: () {
              setState(() {
                _searchCtrl.clear();
                _searchQuery = '';
                _selectedCategoryFilter = null;
                _selectedStatusFilter = null;
                _selectedSourceModuleFilter = null;
                _statusTab = provider.allTabKey;
              });
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.filter_alt_off_rounded,
                    size: 15,
                    color: Color(0xFFDC2626),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    TranslationHelper.translate(
                        context, provider.clearFiltersLabel),
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFDC2626),
                    ),
                  ),
                ],
              ),
            ),
          )
        : const SizedBox.shrink();

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 1080;
          if (isDesktop) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 3, child: searchWidget),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: sourceModuleWidget),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: categoryWidget),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: statusWidget),
                if (hasFilters) ...[
                  const SizedBox(width: 10),
                  clearFiltersWidget,
                ],
              ],
            );
          }
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.start,
            children: [
              SizedBox(width: 240, child: searchWidget),
              sourceModuleWidget,
              categoryWidget,
              statusWidget,
              if (hasFilters) clearFiltersWidget,
            ],
          );
        },
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════════
  // REUSABLE NOTCH-LABEL DROPDOWN COMPONENT (Matching Image 2 Style)
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildNotchDropdown<T>({
    required String label,
    required IconData icon,
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
    bool isActive = false,
    Color? activeBorderColor,
    double width = 210,
    double? menuWidth,
    DropdownButtonBuilder? selectedItemBuilder,
  }) {
    final borderColor = isActive
        ? (activeBorderColor ?? const Color(0xFF1E3A8A))
        : const Color(0xFFCBD5E1);
    final labelColor = isActive
        ? (activeBorderColor ?? const Color(0xFF1E3A8A))
        : const Color(0xFF64748B);

    return SizedBox(
      width: width,
      height: 44,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: TranslationHelper.translate(context, label),
          labelStyle: GoogleFonts.poppins(
            fontSize: 10.5,
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
            color: labelColor,
          ),
          floatingLabelBehavior: FloatingLabelBehavior.always,
          isDense: true,
          contentPadding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide:
                BorderSide(color: borderColor, width: isActive ? 1.5 : 1.0),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide:
                BorderSide(color: borderColor, width: isActive ? 1.5 : 1.0),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: activeBorderColor ?? const Color(0xFF1E3A8A),
              width: 1.8,
            ),
          ),
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isDense: true,
            isExpanded: true,
            menuWidth: menuWidth,
            menuMaxHeight: 460,
            dropdownColor: Colors.white,
            borderRadius: BorderRadius.circular(8),
            elevation: 4,
            selectedItemBuilder: selectedItemBuilder,
            icon: const Icon(
              Icons.arrow_drop_down_rounded,
              color: Color(0xFF64748B),
              size: 20,
            ),
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
            items: items,
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════════
  // DEDICATED HORIZONTAL CASE CARD (Matching Preventive Module Layout in Image 3)
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildPropertyCaseCard(MuddemalPropertyItem p, int index) {
    const Color statusColor = AppColors.navyDark;
    const Color statusBg = Color(0xFFF8FAFC);
    const Color statusBorder = Color(0xFFCBD5E1);

    final accusedOrOwner = p.seizedFrom.isNotEmpty
        ? p.seizedFrom
        : (p.ownerName.isNotEmpty ? p.ownerName : '—');

    Widget buildRowContent(bool isExpandedMode) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 0. Sr. No. Box (Red for Pending, Green for Disposal)
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: statusBorder),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _t('Sr.No'),
                  style: GoogleFonts.poppins(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: statusColor.withValues(alpha: 0.85),
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$index',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),

          // 1. CR No. Pill
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _t('CR No.'),
                  style: GoogleFonts.poppins(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  p.displayCrNumber,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),

          // 1b. Dedicated Source Tab Pill (Dynamic from Database: e.g. Crime (Murder), Crime (Theft), etc.)
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF2FF),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: const Color(0xFFC7D2FE),
              ),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.tab_rounded,
                        size: 9, color: Color(0xFF4338CA)),
                    const SizedBox(width: 3),
                    Text(
                      _t('Head'),
                      style: GoogleFonts.poppins(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF4338CA),
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  p.sourceModuleDisplayName.isNotEmpty
                      ? p.sourceModuleDisplayName
                          .replaceFirst(
                              RegExp(r'^Crime\s*\(', caseSensitive: false), '')
                          .replaceFirst(RegExp(r'\)$'), '')
                          .trim()
                      : _t('Crime'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF312E81),
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),

          // 2. Property Category
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: const Color(0xFFCBD5E1),
              ),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  p.categoryLabel,
                  style: GoogleFonts.poppins(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  p.categoryName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),

          _buildDivider(),

          // 3. Property Description
          isExpandedMode
              ? Expanded(
                  flex: 5,
                  child: _buildFieldColumn(
                    context: context,
                    label: _t('Property Description'),
                    value: p.description,
                    icon: Icons.inventory_2_outlined,
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  label: _t('Property Description'),
                  value: p.description,
                  icon: Icons.inventory_2_outlined,
                ),

          _buildDivider(),

          // 4. Seized From / Accused
          isExpandedMode
              ? Expanded(
                  flex: 4,
                  child: _buildFieldColumn(
                    context: context,
                    label: _t('Seized From / Accused'),
                    value: accusedOrOwner,
                    icon: Icons.person_outline_rounded,
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  label: _t('Seized From / Accused'),
                  value: accusedOrOwner,
                  icon: Icons.person_outline_rounded,
                ),

          _buildDivider(),

          // 5. Seizure Date
          isExpandedMode
              ? Expanded(
                  flex: 3,
                  child: _buildFieldColumn(
                    context: context,
                    label: _t('Seizure Date'),
                    value: _formatDisplayDate(p.seizureDate),
                    icon: Icons.calendar_today_outlined,
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  label: _t('Seizure Date'),
                  value: _formatDisplayDate(p.seizureDate),
                  icon: Icons.calendar_today_outlined,
                ),

          _buildDivider(),

          // 6. Valuation
          isExpandedMode
              ? Expanded(
                  flex: 3,
                  child: _buildFieldColumn(
                    context: context,
                    label: _t('Value'),
                    value:
                        '₹${NumberFormat('#,##,###').format(p.totalItemValue)}',
                    icon: Icons.currency_rupee_rounded,
                    valueColor: AppColors.navyDark,
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  label: _t('Value'),
                  value:
                      '₹${NumberFormat('#,##,###').format(p.totalItemValue)}',
                  icon: Icons.currency_rupee_rounded,
                  valueColor: AppColors.navyDark,
                ),

          _buildDivider(),

          // 7. Custody Location
          isExpandedMode
              ? Expanded(
                  flex: 4,
                  child: _buildFieldColumn(
                    context: context,
                    label: _t('Custody Location'),
                    value: p.currentCustodyLocation,
                    icon: Icons.location_on_outlined,
                    iconColor: const Color(0xFF0EA5E9),
                    valueColor: const Color(0xFF0284C7),
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  label: _t('Custody Location'),
                  value: p.currentCustodyLocation,
                  icon: Icons.location_on_outlined,
                  iconColor: const Color(0xFF0EA5E9),
                  valueColor: const Color(0xFF0284C7),
                ),

          const SizedBox(width: 8),

          // 8. Status Badge
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: statusBorder,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _t('Status'),
                  style: GoogleFonts.poppins(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: statusColor.withValues(alpha: 0.85),
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  TranslationHelper.translate(
                    context,
                    p.propertyStatus,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // 9. Labeled Action Buttons: Edit and Delete (only the officer who
          // added the property), View, PDF
          if (p.canEdit) ...[
            _buildLabeledActionButton(
              context: context,
              icon: Icons.edit_outlined,
              label: _t('Edit'),
              color: AppColors.infoBlue,
              onTap: () async {
                showDialog(
                  context: context,
                  builder: (_) => MuddemalPropertyFormDialog(
                    existingProperty: p,
                  ),
                );
              },
            ),
            const SizedBox(width: 6),
          ],
          if (p.canDelete) ...[
            _buildLabeledActionButton(
              context: context,
              icon: Icons.delete_outline_rounded,
              label: _t('Delete'),
              color: AppColors.dangerRed,
              onTap: () => _confirmDeleteProperty(p),
            ),
            const SizedBox(width: 6),
          ],
          _buildLabeledActionButton(
            context: context,
            icon: Icons.visibility_outlined,
            label: _t('View'),
            color: const Color(0xFFE65100),
            onTap: () {
              showDialog(
                context: context,
                builder: (_) => MuddemalPropertyDetailDialog(
                  property: p,
                ),
              );
            },
          ),
          const SizedBox(width: 6),
          _buildLabeledActionButton(
            context: context,
            icon: Icons.picture_as_pdf_outlined,
            label: _t('PDF'),
            color: const Color(0xFFC53030),
            onTap: () async {
              final theme = await PdfUnicodeFonts.openSansTheme();
              if (!context.mounted) return;
              final doc = DynamicMapPdf.buildLandscapeDataTableDocument(
                theme: theme,
                title: 'Muddemal Property — ${p.displayCrNumber}',
                rows: [
                  {
                    _t('Sr. No.'): '$index',
                    _t('CR No.'): p.displayCrNumber,
                    _t('Head'): p.sourceModuleDisplayName.isNotEmpty
                        ? p.sourceModuleDisplayName
                        : _t('Crime'),
                    _t('Type'): p.categoryName,
                    _t('Property Description'): p.description,
                    _t('Seized From'): accusedOrOwner,
                    _t('Seizure Date'): p.seizureDate ?? '—',
                    _t('Valuation'):
                        '₹${NumberFormat('#,##,###').format(p.totalItemValue)}',
                    _t('Custody Location'): p.currentCustodyLocation.isNotEmpty
                        ? p.currentCustodyLocation
                        : '—',
                    _t('Status'): p.propertyStatus,
                  },
                ],
                prependSerial: false,
                columnOrder: [
                  _t('Sr. No.'),
                  _t('CR No.'),
                  _t('Head'),
                  _t('Type'),
                  _t('Property Description'),
                  _t('Seized From'),
                  _t('Seizure Date'),
                  _t('Valuation'),
                  _t('Custody Location'),
                  _t('Status'),
                ],
              );
              await CustomPdfPreviewDialog.show(
                context: context,
                title: 'Muddemal Property — ${p.displayCrNumber}',
                fileName:
                    'Muddemal_${p.displayCrNumber.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}.pdf',
                buildPdf: (_) async => doc.save(),
              );
            },
          ),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 1050;
          if (isWide) {
            return buildRowContent(true);
          }
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 1050),
              child: buildRowContent(false),
            ),
          );
        },
      ),
    );
  }

  /// Formats an ISO date (yyyy-MM-dd) from the API as dd/MM/yyyy.
  String _formatDisplayDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '—';
    final parsed = DateTime.tryParse(raw.trim());
    return parsed == null ? raw : DateFormat('dd/MM/yyyy').format(parsed);
  }

  Widget _buildDivider() {
    return Container(
      width: 1,
      height: 26,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: const Color(0xFFE2E8F0),
    );
  }

  Widget _buildFieldColumn({
    required BuildContext context,
    required String label,
    required String value,
    IconData? icon,
    Color? iconColor,
    Color? valueColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon,
                  size: 11.5, color: iconColor ?? const Color(0xFF64748B)),
              const SizedBox(width: 3.5),
            ],
            Flexible(
              child: Text(
                TranslationHelper.translate(context, label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF64748B),
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Tooltip(
          message: value,
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: valueColor ?? const Color(0xFF0F172A),
              height: 1.1,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDeleteProperty(MuddemalPropertyItem p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete property?',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        content: Text(
          '"${p.description}" (CR ${p.displayCrNumber}) and its movement, FSL '
          'and disposal records will be deleted. This cannot be undone.',
          style: GoogleFonts.poppins(fontSize: 13),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.dangerRed,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final provider = context.read<MuddemalProvider>();
    final deleted = await provider.deleteProperty(p.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(deleted
          ? _t('Property deleted.')
          : provider.errorMessage ?? _t('Could not delete the property.')),
    ));
  }

  Widget _buildLabeledActionButton({
    required BuildContext context,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    final fgColor = color ?? const Color(0xFF1E293B);
    return Tooltip(
      message: TranslationHelper.translate(context, label),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 38,
          width: 38,
          padding: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFCBD5E1), width: 1.1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: fgColor),
              const SizedBox(height: 1.5),
              Text(
                TranslationHelper.translate(context, label),
                maxLines: 1,
                style: GoogleFonts.poppins(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w600,
                  color: fgColor,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required bool hasFilters,
    required VoidCallback onReset,
  }) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 450),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.lightBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: Color(0xFFE0F2FE),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.search_off_rounded,
                size: 38,
                color: Color(0xFF0284C7),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              hasFilters
                  ? _t('No Matching Properties')
                  : _t('No Properties Registered'),
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.navyDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasFilters
                  ? _t(
                      'No records match the given CR No., Accused, Description, or filter criteria.')
                  : _t(
                      'Seized properties will appear here once registered or synced from cases.'),
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: AppColors.lightSubText,
                height: 1.4,
              ),
            ),
            if (hasFilters) ...[
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: onReset,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(
                  TranslationHelper.translate(context, 'Reset All Filters'),
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyAlertCard(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Text(
          message,
          style:
              GoogleFonts.poppins(fontSize: 12, color: AppColors.lightSubText),
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════════
  // TAB 3: DASHBOARDS & REPORTS
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildDashboardsTab(MuddemalProvider provider) {
    final seized = provider.seizedDashboard;
    final pending = provider.pendingDashboard;

    final categories = (seized['all_categories_breakdown'] is List)
        ? (seized['all_categories_breakdown'] as List).whereType<Map>().toList()
        : [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Filter Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _t('Muddemal Executive Analytics & Audit Reports'),
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyDark,
                ),
              ),
              DropdownButton<int>(
                value: provider.availableYears.contains(provider.selectedYear)
                    ? provider.selectedYear
                    : (provider.availableYears.isNotEmpty
                        ? provider.availableYears.first
                        : DateTime.now().year),
                items: provider.availableYears
                    .map((y) =>
                        DropdownMenuItem(value: y, child: Text('Year $y')))
                    .toList(),
                onChanged: (y) {
                  if (y != null) provider.setYear(y);
                },
              ),
            ],
          ),
          const SizedBox(height: 16),

          // DASHBOARD A: the police Stolen and Recovered Property
          // statement: its filters, its year-to-date totals, then the table
          _buildStatementToolbar(provider),
          const SizedBox(height: 10),
          if (provider.isStatementLoading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (provider.statement.isEmpty)
            _buildEmptyAlertCard(_t('Could not load the statement.'))
          else ...[
            ..._buildStatementSummary(provider),
            const SizedBox(height: 12),
            StolenRecoveredStatement(report: provider.statement),
          ],
          const SizedBox(height: 24),

          // DASHBOARD B: Stolen Property, ranked by value: only the
          // categories that hold property; the empty ones fold away
          _buildDashboardHeader(
              'B. Stolen Property Dashboard', Icons.inventory_2_rounded),
          const SizedBox(height: 10),
          if (categories.isEmpty)
            _buildEmptyAlertCard(_t('No property categories data.'))
          else
            _buildSeizedRanking(seized, categories.cast<Map>()),

          const SizedBox(height: 24),

          // DASHBOARD C: Pending Muddemal
          _buildDashboardHeader(
              'C. Pending Muddemal Dashboard', Icons.pending_actions_rounded),
          const SizedBox(height: 10),
          // The cards of the server's analytics.pending_cards setting
          Row(
            children: [
              for (final (i, card)
                  in provider.pendingDashboardCards.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                _buildDashCard(
                    '${card['label'] ?? ''}',
                    pending['${card['value'] ?? ''}']?.toString() ?? '0',
                    _cardColor('${card['color'] ?? ''}')),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// Dashboard A's totals cards, from the statement's Total row in the
  /// "Upto <month> <year>" column, for the picked district / station
  List<Widget> _buildStatementSummary(MuddemalProvider provider) {
    final report = provider.statement;
    final periods = (report['periods'] as List? ?? const []).cast<Object?>();
    final rows = (report['rows'] as List? ?? const []).whereType<Map>();
    final totalRow = rows.where((r) => r['kind'] == 'total').firstOrNull;
    final values =
        totalRow?['values'] is List ? totalRow!['values'] as List : const [];
    // Columns: month, month last year, upto month, upto month last year
    final i = values.length > 2 ? 2 : (values.isEmpty ? -1 : 0);
    final cell = i >= 0 && values[i] is Map ? values[i] as Map : const {};
    final period = i >= 0 && i < periods.length ? '${periods[i]}' : '';
    final money = NumberFormat('#,##,###');
    String n(Object? v) => v is num ? money.format(v.round()) : '0';

    if (cell.isEmpty) return const [];
    return [
      if (period.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('Total – $period',
              style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.lightSubText)),
        ),
      Row(
        children: [
          _buildDashCard(
              'Registered Cases', n(cell['registered']), AppColors.navyMid),
          const SizedBox(width: 10),
          _buildDashCard(
              'Detected Cases',
              '${n(cell['detected'])} (${cell['detected_percent'] ?? 0}%)',
              const Color(0xFF7C3AED)),
          const SizedBox(width: 10),
          _buildDashCard(
              'Stolen Value', '₹${n(cell['stolen'])}', AppColors.dangerRed),
          const SizedBox(width: 10),
          _buildDashCard('Recovered Value', '₹${n(cell['recovered'])}',
              AppColors.successGreen),
          const SizedBox(width: 10),
          _buildDashCard('Recovery Rate', '${cell['recovered_percent'] ?? 0}%',
              const Color(0xFF0891B2)),
        ],
      ),
    ];
  }

  /// Dashboard B's empty categories shown. A notifier, not setState: the
  /// dashboards are on a pushed page that this screen's setState never
  /// rebuilds.
  final ValueNotifier<bool> _showEmptyCategories = ValueNotifier(false);

  static double _num(Object? v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

  /// Add Property is hidden from the officers the server's access setting
  /// names: 'supervisor', 'cp_level', 'sp_level'
  static bool _canAddProperty(AuthProvider auth, MuddemalProvider provider) {
    final access = provider.configs['access'];
    final hidden = access is Map && access['add_property_hidden_for'] is List
        ? (access['add_property_hidden_for'] as List).map((e) => '$e').toSet()
        : const <String>{};
    return !((hidden.contains('supervisor') && auth.isSupervisor) ||
        (hidden.contains('cp_level') &&
            SeniorOfficerRoles.isCpLevel(auth.designation)) ||
        (hidden.contains('sp_level') &&
            SeniorOfficerRoles.isSpLevel(auth.designation)));
  }

  /// Screen text, or what the server's screen_text setting puts for it
  String _t(String text) => context.read<MuddemalProvider>().screenText(text);

  /// A dashboard card's colour: a name (warning, purple, danger, navy,
  /// success) or a #hex
  static Color _cardColor(String name) {
    switch (name) {
      case 'warning':
        return AppColors.warningOrange;
      case 'purple':
        return const Color(0xFF7C3AED);
      case 'danger':
        return AppColors.dangerRed;
      case 'success':
        return AppColors.successGreen;
      case 'navy':
        return AppColors.navyMid;
    }
    final hex = name.replaceFirst('#', '');
    final v = int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
    return v == null ? AppColors.navyMid : Color(v);
  }

  /// A category's icon: the server's category_icons setting names it
  /// (unknown codes or names get a box)
  IconData _categoryIconFor(String code) {
    final name = context.read<MuddemalProvider>().categoryIconName(code);
    return _iconNames[name] ?? Icons.category_outlined;
  }

  /// Icons a category_icons setting can name
  static const _iconNames = <String, IconData>{
    'directions_car_rounded': Icons.directions_car_rounded,
    'two_wheeler_rounded': Icons.two_wheeler_rounded,
    'report_gmailerrorred_rounded': Icons.report_gmailerrorred_rounded,
    'assignment_turned_in_outlined': Icons.assignment_turned_in_outlined,
    'inventory_2_outlined': Icons.inventory_2_outlined,
    'gpp_maybe_outlined': Icons.gpp_maybe_outlined,
    'local_bar_outlined': Icons.local_bar_outlined,
    'medication_outlined': Icons.medication_outlined,
    'casino_outlined': Icons.casino_outlined,
    'devices_other_outlined': Icons.devices_other_outlined,
    'smartphone_outlined': Icons.smartphone_outlined,
    'payments_outlined': Icons.payments_outlined,
    'currency_rupee_rounded': Icons.currency_rupee_rounded,
    'diamond_outlined': Icons.diamond_outlined,
    'description_outlined': Icons.description_outlined,
    'science_outlined': Icons.science_outlined,
    'gavel_rounded': Icons.gavel_rounded,
    'help_outline_rounded': Icons.help_outline_rounded,
    'local_fire_department_outlined': Icons.local_fire_department_outlined,
    'forest_outlined': Icons.forest_outlined,
    'storage_rounded': Icons.storage_rounded,
    'warning_amber_rounded': Icons.warning_amber_rounded,
    'category_outlined': Icons.category_outlined,
  };

  /// Total value, items in custody and categories in use, then the
  /// categories that hold property, largest value first, each with a bar
  /// of its share; the empty ones under "Show N empty categories".
  Widget _buildSeizedRanking(Map seized, List<Map> categories) {
    final money = NumberFormat('#,##,###');
    String rupees(double v) => '₹${money.format(v.round())}';

    final used = categories
        .where((c) => _num(c['count']) > 0 || _num(c['total_value']) > 0)
        .toList()
      ..sort((a, b) {
        final byValue =
            _num(b['total_value']).compareTo(_num(a['total_value']));
        return byValue != 0
            ? byValue
            : _num(b['count']).compareTo(_num(a['count']));
      });
    final empty = categories.where((c) => !used.contains(c)).toList();
    final items = used.fold<double>(0, (s, c) => s + _num(c['count']));
    final maxValue = used.fold<double>(
        0, (m, c) => _num(c['total_value']) > m ? _num(c['total_value']) : m);

    Widget kpi(String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.lightBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: GoogleFonts.poppins(
                        fontSize: 11, color: AppColors.lightSubText)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navyDark)),
                ),
              ],
            ),
          ),
        );

    Widget row(Map c, {bool muted = false}) {
      final value = _num(c['total_value']);
      final count = _num(c['count']).round();
      final share = maxValue > 0 ? value / maxValue : 0.0;
      final narrow = MediaQuery.sizeOf(context).width < 600;
      final name = Row(
        children: [
          Icon(_categoryIconFor('${c['category_code'] ?? ''}'),
              size: 18,
              color: muted ? AppColors.lightSubText : AppColors.navyMid),
          const SizedBox(width: 8),
          Expanded(
            child: Text('${c['category_name'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color:
                        muted ? AppColors.lightSubText : AppColors.navyDark)),
          ),
        ],
      );
      final bar = ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: share,
          minHeight: 8,
          backgroundColor: const Color(0xFFEDF1F7),
          color: AppColors.navyMid,
        ),
      );
      final figures = [
        SizedBox(
          width: 110,
          child: Text(rupees(value),
              textAlign: TextAlign.right,
              style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: muted ? AppColors.lightSubText : AppColors.navyDark)),
        ),
        SizedBox(
          width: 64,
          child: Text('$count ${count == 1 ? 'item' : 'items'}',
              textAlign: TextAlign.right,
              style: GoogleFonts.poppins(
                  fontSize: 11.5, color: AppColors.lightSubText)),
        ),
      ];
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.lightBorder)),
        ),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [Expanded(child: name), ...figures]),
                  if (!muted) ...[const SizedBox(height: 6), bar],
                ],
              )
            : Row(
                children: [
                  SizedBox(width: 260, child: name),
                  const SizedBox(width: 12),
                  Expanded(child: muted ? const SizedBox() : bar),
                  const SizedBox(width: 12),
                  ...figures,
                ],
              ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightBorder.withOpacity(0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            kpi(_t('Total value'),
                rupees(_num(seized['total_seized_property_value']))),
            const SizedBox(width: 10),
            kpi(_t('Items in custody'), money.format(items.round())),
            const SizedBox(width: 10),
            kpi(
                _t('Categories used'),
                _t('{used} of {total}')
                    .replaceAll('{used}', '${used.length}')
                    .replaceAll('{total}', '${categories.length}')),
          ]),
          const SizedBox(height: 14),
          if (used.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('No property in custody yet.',
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: AppColors.lightSubText)),
            ),
          for (final c in used) row(c),
          if (empty.isNotEmpty)
            ValueListenableBuilder<bool>(
              valueListenable: _showEmptyCategories,
              builder: (_, show, __) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (show)
                    for (final c in empty) row(c, muted: true),
                  Container(
                    decoration: const BoxDecoration(
                      border:
                          Border(top: BorderSide(color: AppColors.lightBorder)),
                    ),
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _showEmptyCategories.value = !show,
                      icon: Icon(
                          show
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 18),
                      label: Text(
                        show
                            ? _t('Hide empty categories')
                            : _t(empty.length == 1
                                    ? 'Show {n} empty category'
                                    : 'Show {n} empty categories')
                                .replaceAll('{n}', '${empty.length}'),
                        style: GoogleFonts.poppins(
                            fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      style: TextButton.styleFrom(
                          foregroundColor: AppColors.navyMid,
                          padding: const EdgeInsets.symmetric(horizontal: 4)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDashboardHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.navyMid),
        const SizedBox(width: 8),
        Text(
          _t(title),
          style: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.navyDark,
          ),
        ),
      ],
    );
  }

  Widget _buildDashCard(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.lightBorder.withOpacity(0.6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_t(label),
                style: GoogleFonts.poppins(
                    fontSize: 11, color: AppColors.lightSubText)),
            const SizedBox(height: 4),
            Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatementToolbar(MuddemalProvider provider) {
    final thisYear = DateTime.now().year;
    final districts = _unitOptions(_t('All Districts'),
        provider.statement['districts'], provider.statementDistrict);
    final stations = _unitOptions(_t('All Stations'),
        provider.statement['stations'], provider.statementStation);
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          IntrinsicWidth(
            child: _buildDashboardHeader(
                'A. Stolen and Recovered Property', Icons.security_rounded),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (districts.length > 1)
                _buildReportPicker<String>(
                  value: provider.statementDistrict,
                  options: districts,
                  onChanged: (d) => provider.loadStatement(district: d),
                ),
              // One station only: nothing to pick
              if (stations.length > 2 || provider.statementStation.isNotEmpty)
                _buildReportPicker<String>(
                  value: provider.statementStation,
                  options: stations,
                  onChanged: (s) => provider.loadStatement(station: s),
                ),
              _buildReportPicker<int>(
                value: provider.statementMonth,
                options: {for (var m = 1; m <= 12; m++) m: _monthName(m)},
                onChanged: (m) => provider.loadStatement(month: m),
              ),
              _buildReportPicker<int>(
                value: provider.statementYear,
                options: {
                  for (var y = thisYear; y > thisYear - 5; y--) y: '$y'
                },
                onChanged: (y) => provider.loadStatement(year: y),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// [all], the units the server offers, and always the [picked] one.
  Map<String, String> _unitOptions(String all, Object? names, String picked) =>
      {
        '': all,
        for (final n in (names as List? ?? const [])) '$n': '$n',
        if (picked.isNotEmpty) picked: picked,
      };

  String _monthName(int month) =>
      DateFormat.MMMM().format(DateTime(2000, month));

  /// Same look as the month and year pickers in Monthly Reports.
  Widget _buildReportPicker<T>({
    required T value,
    required Map<T, String> options,
    required ValueChanged<T> onChanged,
  }) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          menuMaxHeight: 260,
          borderRadius: BorderRadius.circular(10),
          icon: const Icon(Icons.keyboard_arrow_down_rounded,
              size: 18, color: AppColors.navyMid),
          items: [
            for (final o in options.entries)
              DropdownMenuItem(
                value: o.key,
                child: Text(
                  TranslationHelper.translate(context, o.value),
                  style: GoogleFonts.poppins(
                      fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

/// A row of the Pending table: the property statuses it counts
class _PendingRow {
  final String key;
  final String label;
  final List<String> statuses;

  /// Properties the row counts besides its statuses (FSL report pending:
  /// those whose case has no "FSL / CA Send" tick)
  final bool Function(MuddemalPropertyItem)? alsoCounts;

  /// The rows above it: a property one of them counts is not counted here
  final List<_PendingRow> above;

  /// Counted before every other row, wherever it shows
  final bool first;

  const _PendingRow(
      {required this.key,
      required this.label,
      required this.statuses,
      this.alsoCounts,
      this.above = const [],
      this.first = false});

  /// This row below [rows]
  _PendingRow after(List<_PendingRow> rows) => _PendingRow(
      key: key,
      label: label,
      statuses: statuses,
      alsoCounts: alsoCounts,
      above: rows,
      first: first);

  /// What the row's own rule says, whatever the rows above count
  bool fits(MuddemalPropertyItem p) {
    final status = p.propertyStatus.trim().toLowerCase();
    return statuses.any((s) => s.trim().toLowerCase() == status) ||
        (alsoCounts?.call(p) ?? false);
  }

  bool matches(MuddemalPropertyItem p) =>
      fits(p) && !above.any((r) => r.matches(p));
}
