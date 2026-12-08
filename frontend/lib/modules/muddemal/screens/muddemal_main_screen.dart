// ignore_for_file: deprecated_member_use, prefer_const_constructors, use_build_context_synchronously
// lib/modules/muddemal/screens/muddemal_main_screen.dart
// Production-ready Digital Muddemal / Property Management Module.
// Features: CR selection, dynamic multiple properties, backend valuation,
// FSL alerts (7, 15, 30 days), custody chain, disposals, and backend-driven analytics.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../providers/auth_provider.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/translation_helper.dart';
import '../../../utils/app_constants.dart';
import '../../../utils/case_visibility.dart';
import '../../../utils/dynamic_map_pdf.dart';
import '../../../utils/pdf_unicode_fonts.dart';
import '../../../widgets/custom_pdf_preview_dialog.dart';
import '../../../widgets/monthly_crime_comparative_table.dart'
    show showReportCasesDialog;
import '../models/muddemal_models.dart';
import '../providers/muddemal_provider.dart';
import '../widgets/muddemal_property_form_dialog.dart';
import '../widgets/muddemal_property_detail_dialog.dart';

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
  String _statusTab = 'All'; // 'All', 'Pending', 'Disposal'
  bool _yearWiseReport = false; // Analytics report: month-wise or year-wise
  int _reportMonth = 0; // Analytics report month, 0 = all months

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final auth = context.read<AuthProvider>();
      final provider = context.read<MuddemalProvider>();

      final station = auth.activeStation.isNotEmpty
          ? auth.activeStation
          : (auth.stationName.isNotEmpty ? auth.stationName : 'All Stations');

      await provider.loadInitialMetadata(stationName: station);

      if (widget.initialCaseId != null && widget.initialCrNumber != null) {
        await provider.selectCase(
          caseId: widget.initialCaseId!,
          crNumber: widget.initialCrNumber!,
          stationName: station,
        );
      }

      await provider.loadFSLAlerts();
      await provider.loadDashboards();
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MuddemalProvider>();
    final properties = provider.properties;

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
              'Muddemal',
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
          if (!(context.watch<AuthProvider>().isSupervisor ||
              SeniorOfficerRoles.isCpLevel(
                  context.watch<AuthProvider>().designation) ||
              SeniorOfficerRoles.isSpLevel(
                  context.watch<AuthProvider>().designation)))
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
                    page: DefaultTabController(
                      length: 2,
                      child: Scaffold(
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
                            'Muddemal Summary',
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navyDark,
                            ),
                          ),
                          bottom: TabBar(
                            labelColor: AppColors.navyDark,
                            unselectedLabelColor: AppColors.lightSubText,
                            indicatorColor: const Color(0xFF1976D2),
                            indicatorWeight: 2.5,
                            labelStyle: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                            unselectedLabelStyle: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                            tabs: const [
                              Tab(text: 'FSL Alerts'),
                              Tab(text: 'Analytics & Reports'),
                            ],
                          ),
                        ),
                        body: TabBarView(
                          children: [
                            _buildAlertsTab(provider),
                            _buildDashboardsTab(provider),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.analytics_outlined,
                  size: 16, color: AppColors.navyDark),
              label: Text(
                'Summary',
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
          final isSelected = _statusTab == item.key;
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
    final auth = context.read<AuthProvider>();
    final visMode = CaseVisibility.resolveFor(auth);
    final activeStation = auth.activeStation.trim().toLowerCase();
    final officerName = auth.displayName.trim().toLowerCase();

    final properties = provider.properties.where((p) {
      // 0. Hierarchy & Station Visibility filter
      if (!auth.isSupervisor &&
          activeStation.isNotEmpty &&
          activeStation != 'all' &&
          p.stationName.trim().isNotEmpty &&
          p.stationName.trim().toLowerCase() != activeStation) {
        return false;
      }
      if (visMode == CaseVisibilityMode.ownCasesOnly &&
          officerName.isNotEmpty &&
          p.ioName.trim().isNotEmpty &&
          p.ioName.trim().toLowerCase() != officerName) {
        return false;
      }

      // 1. Dynamic database-configured Status Tab filter
      if (!provider.propertyMatchesTab(_statusTab, p)) {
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
        _statusTab != 'All';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── TOP METRIC / VALUATION CARDS ROW (Matching Image 1) ────
        _buildValuationCards(provider, properties),

        // ── TOOLBAR (Search + Notch Dropdowns - Matching Image 2) ──
        _buildToolbar(provider, properties.length, provider.properties.length),

        // ── PROPERTIES LIST / EMPTY STATE ──────────────────────────
        Expanded(
          child: properties.isEmpty
              ? _buildEmptyState(
                  hasFilters: hasFilters,
                  onReset: () {
                    setState(() {
                      _searchCtrl.clear();
                      _searchQuery = '';
                      _selectedCategoryFilter = null;
                      _selectedStatusFilter = null;
                      _selectedSourceModuleFilter = null;
                      _statusTab = 'All';
                    });
                  },
                )
              : ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  itemCount: properties.length,
                  itemBuilder: (context, i) {
                    final p = properties[i];
                    return _buildPropertyCaseCard(p, i + 1);
                  },
                ),
        ),
      ],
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
        _statusTab != 'All';

    if (!hasActiveFilters && vals.isNotEmpty) {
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
        final isStolen = p.categoryCode == 'STOLEN_PROPERTY' ||
            p.propertyStatus == 'Stolen – Not Recovered' ||
            p.propertyStatus == 'Recovered';
        if (isStolen) {
          stolen += p.totalItemValue;
          if (p.propertyStatus == 'Recovered') {
            recovered += p.totalItemValue;
          }
        } else {
          seized += p.totalItemValue;
        }
        if (p.currentCustodyLocation.contains('Muddemal Room') ||
            p.currentCustodyLocation.contains('मालखाना')) {
          inCustodyCount++;
        }
      }
    }

    final nf = NumberFormat('#,##,###');

    final card1 = _buildMetricCard(
      title: 'Total Seized Value',
      value: '₹${nf.format(seized.round())}',
      icon: Icons.inventory_2_outlined,
      iconColor: AppColors.navyDark,
      iconContainerBg: const Color(0xFFF1F5F9),
      cardBg: Colors.white,
      cardBorder: const Color(0xFFE2E8F0),
    );

    final card3 = _buildMetricCard(
      title: 'Stolen vs Recovered',
      value: '₹${nf.format(stolen.round())} / ₹${nf.format(recovered.round())}',
      icon: Icons.mobile_friendly_rounded,
      iconColor: AppColors.navyDark,
      iconContainerBg: const Color(0xFFF1F5F9),
      cardBg: Colors.white,
      cardBorder: const Color(0xFFE2E8F0),
    );

    final card4 = _buildMetricCard(
      title: 'In Custody (मालखाना)',
      value: '$inCustodyCount Properties',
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
                _statusTab = 'All';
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
                  'Sr.No',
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
                  'CR No.',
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
                      'Head',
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
                      : 'Crime',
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
                    label: 'Property Description',
                    value: p.description,
                    icon: Icons.inventory_2_outlined,
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  label: 'Property Description',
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
                    label: 'Seized From / Accused',
                    value: accusedOrOwner,
                    icon: Icons.person_outline_rounded,
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  label: 'Seized From / Accused',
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
                    label: 'Seizure Date',
                    value: _formatDisplayDate(p.seizureDate),
                    icon: Icons.calendar_today_outlined,
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  label: 'Seizure Date',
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
                    label: 'Value',
                    value:
                        '₹${NumberFormat('#,##,###').format(p.totalItemValue)}',
                    icon: Icons.currency_rupee_rounded,
                    valueColor: AppColors.navyDark,
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  label: 'Value',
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
                    label: 'Custody Location',
                    value: p.currentCustodyLocation,
                    icon: Icons.location_on_outlined,
                    iconColor: const Color(0xFF0EA5E9),
                    valueColor: const Color(0xFF0284C7),
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  label: 'Custody Location',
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
                  'Status',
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

          // 9. Labeled Action Buttons: Edit, View
          _buildLabeledActionButton(
            context: context,
            icon: Icons.edit_outlined,
            label: 'Edit',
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
          _buildLabeledActionButton(
            context: context,
            icon: Icons.visibility_outlined,
            label: 'View',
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
            label: 'PDF',
            color: const Color(0xFFC53030),
            onTap: () async {
              final theme = await PdfUnicodeFonts.openSansTheme();
              if (!context.mounted) return;
              final doc = DynamicMapPdf.buildLandscapeDataTableDocument(
                theme: theme,
                title: 'Muddemal Property — ${p.displayCrNumber}',
                rows: [
                  {
                    'Sr. No.': '$index',
                    'CR No.': p.displayCrNumber,
                    'Head': p.sourceModuleDisplayName.isNotEmpty
                        ? p.sourceModuleDisplayName
                        : 'Crime',
                    'Type': p.categoryName,
                    'Property Description': p.description,
                    'Seized From': accusedOrOwner,
                    'Seizure Date': p.seizureDate ?? '—',
                    'Valuation':
                        '₹${NumberFormat('#,##,###').format(p.totalItemValue)}',
                    'Custody Location': p.currentCustodyLocation.isNotEmpty
                        ? p.currentCustodyLocation
                        : '—',
                    'Status': p.propertyStatus,
                  },
                ],
                prependSerial: false,
                columnOrder: const [
                  'Sr. No.',
                  'CR No.',
                  'Head',
                  'Type',
                  'Property Description',
                  'Seized From',
                  'Seizure Date',
                  'Valuation',
                  'Custody Location',
                  'Status',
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
                  ? 'No Matching Properties'
                  : 'No Properties Registered',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.navyDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasFilters
                  ? 'No records match the given CR No., Accused, Description, or filter criteria.'
                  : 'Seized properties will appear here once registered or synced from cases.',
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

  // ═════════════════════════════════════════════════════════════════════════════
  // TAB 2: FSL ALERTS & CHAIN OF CUSTODY
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildAlertsTab(MuddemalProvider provider) {
    final alerts = provider.fslAlerts;
    final summary = (alerts['summary'] is Map)
        ? Map<String, dynamic>.from(alerts['summary'] as Map)
        : <String, dynamic>{};

    final sendAlerts = (alerts['send_pending_alerts'] is List)
        ? (alerts['send_pending_alerts'] as List).whereType<Map>().toList()
        : [];
    final reportAlerts = (alerts['report_pending_alerts'] is List)
        ? (alerts['report_pending_alerts'] as List).whereType<Map>().toList()
        : [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Threshold summary banner
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.lightBorder.withOpacity(0.6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'FSL Escalation Alerts (Backend Configured Thresholds: 7, 15, 30 Days)',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navyDark,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      onPressed: () => provider.loadFSLAlerts(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _buildAlertStatCard(
                      'Critical (≥ 30 Days)',
                      summary['critical_30_days']?.toString() ?? '0',
                      AppColors.dangerRed,
                      Icons.warning_rounded,
                    ),
                    const SizedBox(width: 12),
                    _buildAlertStatCard(
                      'Warning (15-29 Days)',
                      summary['warning_15_days']?.toString() ?? '0',
                      AppColors.warningOrange,
                      Icons.access_time_filled_rounded,
                    ),
                    const SizedBox(width: 12),
                    _buildAlertStatCard(
                      'Alert (7-14 Days)',
                      summary['alert_7_days']?.toString() ?? '0',
                      const Color(0xFFD97706),
                      Icons.alarm_rounded,
                    ),
                    const SizedBox(width: 12),
                    _buildAlertStatCard(
                      'Total Pending',
                      summary['total_alerts']?.toString() ?? '0',
                      AppColors.navyMid,
                      Icons.biotech_rounded,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Section 1: FSL Send Pending
          _buildAlertSectionHeader(
            'FSL Dispatch Pending (Examination Required but not dispatched)',
            sendAlerts.length,
            AppColors.warningOrange,
          ),
          const SizedBox(height: 10),
          if (sendAlerts.isEmpty)
            _buildEmptyAlertCard('No properties pending FSL dispatch.')
          else
            ...sendAlerts
                .map((a) => _buildAlertItemCard(a, isSendPending: true)),

          const SizedBox(height: 24),

          // Section 2: FSL Report Pending
          _buildAlertSectionHeader(
            'FSL Report Pending (Dispatched to Lab but report not yet received)',
            reportAlerts.length,
            const Color(0xFF7C3AED),
          ),
          const SizedBox(height: 10),
          if (reportAlerts.isEmpty)
            _buildEmptyAlertCard('No laboratory reports currently pending.')
          else
            ...reportAlerts
                .map((a) => _buildAlertItemCard(a, isSendPending: false)),
        ],
      ),
    );
  }

  Widget _buildAlertStatCard(
      String label, String value, Color color, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                Text(
                  label,
                  style: GoogleFonts.poppins(
                      fontSize: 11, color: AppColors.lightSubText),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertSectionHeader(String title, int count, Color color) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 8),
        Text(
          '$title ($count)',
          style: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.navyDark,
          ),
        ),
      ],
    );
  }

  Widget _buildAlertItemCard(Map a, {required bool isSendPending}) {
    final days = a['days_pending'] ?? 0;
    Color tierColor = AppColors.navyMid;
    if (days >= 30) {
      tierColor = AppColors.dangerRed;
    } else if (days >= 15) {
      tierColor = AppColors.warningOrange;
    } else if (days >= 7) {
      tierColor = const Color(0xFFD97706);
    }

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: tierColor.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: tierColor.withOpacity(0.12),
              child: Icon(Icons.alarm_rounded, color: tierColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${a['property_uid']} — ${a['category_name']}',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppColors.navyDark,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: tierColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$days Days Pending',
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    a['description']?.toString() ?? '',
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: AppColors.navyDark),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'CR: ${a['cr_number']} | IO: ${a['io_name']} | Station: ${a['station_name']}',
                    style: GoogleFonts.poppins(
                        fontSize: 11, color: AppColors.lightSubText),
                  ),
                ],
              ),
            ),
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
    final stolen = provider.stolenDashboard;
    final seized = provider.seizedDashboard;
    final pending = provider.pendingDashboard;
    final myReport = provider.monthlyYearlyReport;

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
                'Muddemal Executive Analytics & Audit Reports',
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

          // DASHBOARD A: Stolen Property
          _buildDashboardHeader('A. Stolen Property & Recovery Dashboard',
              Icons.security_rounded),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildDashCard(
                  'Total Theft Cases',
                  stolen['total_theft_cases']?.toString() ?? '0',
                  AppColors.navyMid),
              const SizedBox(width: 10),
              _buildDashCard(
                  'Total Stolen Value',
                  '₹${NumberFormat('#,##,###').format(stolen['total_stolen_property_value'] ?? 0)}',
                  AppColors.dangerRed),
              const SizedBox(width: 10),
              _buildDashCard(
                  'Recovered Value',
                  '₹${NumberFormat('#,##,###').format(stolen['recovered_property_value'] ?? 0)}',
                  AppColors.successGreen),
              const SizedBox(width: 10),
              _buildDashCard(
                  'Recovery Rate',
                  stolen['recovery_percentage']?.toString() ?? 'N/A',
                  const Color(0xFF0891B2)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildDashCard(
                  '100% Recovery Cases',
                  stolen['cases_with_100_recovery']?.toString() ?? '0',
                  AppColors.successGreen),
              const SizedBox(width: 10),
              _buildDashCard(
                  'Partial Recovery Cases',
                  stolen['cases_with_partial_recovery']?.toString() ?? '0',
                  AppColors.warningOrange),
              const SizedBox(width: 10),
              _buildDashCard(
                  'Zero Recovery Cases',
                  stolen['cases_with_zero_recovery']?.toString() ?? '0',
                  AppColors.dangerRed),
            ],
          ),
          const SizedBox(height: 24),

          // DASHBOARD B: Seized Property Breakdown
          _buildDashboardHeader(
              'B. Seized Property Dashboard (Total Value: ₹${NumberFormat('#,##,###').format(seized['total_seized_property_value'] ?? 0)})',
              Icons.inventory_2_rounded),
          const SizedBox(height: 10),
          if (categories.isEmpty)
            _buildEmptyAlertCard('No property categories data.')
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: categories.map((c) {
                return Container(
                  width: 240,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: AppColors.lightBorder.withOpacity(0.6)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c['category_name']?.toString() ?? '',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navyDark,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Count: ${c['count']}',
                              style: GoogleFonts.poppins(
                                  fontSize: 11, color: AppColors.lightSubText)),
                          Text(
                            '₹${NumberFormat('#,##,###').format(c['total_value'] ?? 0)}',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.goldDark,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),

          const SizedBox(height: 24),

          // DASHBOARD C: Pending Muddemal
          _buildDashboardHeader(
              'C. Pending Muddemal Dashboard', Icons.pending_actions_rounded),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildDashCard(
                  'FSL Send Pending',
                  pending['fsl_send_pending_count']?.toString() ?? '0',
                  AppColors.warningOrange),
              const SizedBox(width: 10),
              _buildDashCard(
                  'FSL Report Pending',
                  pending['fsl_report_pending_count']?.toString() ?? '0',
                  const Color(0xFF7C3AED)),
              const SizedBox(width: 10),
              _buildDashCard(
                  'Disposal Pending',
                  pending['disposal_pending_count']?.toString() ?? '0',
                  AppColors.dangerRed),
              const SizedBox(width: 10),
              _buildDashCard(
                  'Vehicles Pending',
                  pending['vehicles_pending_disposal_count']?.toString() ?? '0',
                  AppColors.navyMid),
              const SizedBox(width: 10),
              _buildDashCard(
                  'Pending > 30 Days',
                  pending['long_pending_over_30_days']?.toString() ?? '0',
                  AppColors.dangerRed),
            ],
          ),
          const SizedBox(height: 24),

          // DASHBOARD D: Month-wise and Year-wise Trend Table
          _buildReportToolbar(provider, myReport),
          const SizedBox(height: 10),
          _buildReportTable(myReport),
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
          title,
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
            Text(label,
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

  Widget _buildReportToolbar(MuddemalProvider provider, Map report) {
    final year = provider.selectedYear ??
        int.tryParse('${report['selected_year']}') ??
        DateTime.now().year;
    final years = {year, ...provider.availableYears}.toList()
      ..sort((a, b) => b.compareTo(a));
    final period =
        _reportMonth == 0 ? '$year' : '${_monthName(_reportMonth)} $year';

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
                _yearWiseReport
                    ? 'D. Year-wise Report'
                    : 'D. Month-wise Report ($period)',
                Icons.calendar_view_month_rounded),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildReportPicker<bool>(
                value: _yearWiseReport,
                options: const {false: 'Month-wise', true: 'Year-wise'},
                onChanged: (v) => setState(() => _yearWiseReport = v),
              ),
              if (!_yearWiseReport) ...[
                _buildReportPicker<int>(
                  value: _reportMonth,
                  options: {
                    0: 'All Months',
                    for (var m = 1; m <= 12; m++) m: _monthName(m),
                  },
                  onChanged: (v) => setState(() => _reportMonth = v),
                ),
                _buildReportPicker<int>(
                  value: year,
                  options: {for (final y in years) y: '$y'},
                  onChanged: provider.setYear,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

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

  Widget _buildReportTable(Map report) {
    final rawRows =
        report[_yearWiseReport ? 'yearly_comparison' : 'monthly_report'];
    var rows = rawRows is List ? rawRows.whereType<Map>().toList() : <Map>[];
    if (!_yearWiseReport && _reportMonth != 0) {
      rows = rows.where((r) => r['month_number'] == _reportMonth).toList();
    }
    final yearTotal = report['year_summary'];
    final year = report['selected_year'] ?? '';

    if (rows.isEmpty) {
      return _buildEmptyAlertCard('No report data available.');
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightBorder.withOpacity(0.6)),
      ),
      child: Table(
        border: TableBorder.symmetric(
            inside: BorderSide(color: AppColors.lightBorder.withOpacity(0.4))),
        children: [
          TableRow(
            decoration:
                BoxDecoration(color: AppColors.navyMid.withOpacity(0.06)),
            children: [
              for (final h in [
                _yearWiseReport ? 'Year' : 'Month',
                'Reg.',
                'Det.',
                '%',
                'Stolen',
                'Recovered',
                '%',
              ])
                _buildCell(h, isHeader: true),
            ],
          ),
          for (final r in rows)
            _yearWiseReport
                ? _buildReportRow('${r['year']}', 'Year ${r['year']}', r,
                    r['recovered_value'])
                : _buildReportRow('${r['month_name']}',
                    '${r['month_name']} $year', r, r['recovered_value']),
          if (!_yearWiseReport && yearTotal is Map)
            _buildReportRow('Year $year', 'Year $year', yearTotal,
                yearTotal['recovered_property_value'],
                highlight: true),
        ],
      ),
    );
  }

  TableRow _buildReportRow(
      String label, String period, Map r, dynamic recovered,
      {bool highlight = false}) {
    final nf = NumberFormat('#,##,###');
    Widget cell(String text) => _buildCell(text, isHeader: highlight);
    return TableRow(
      decoration: highlight
          ? BoxDecoration(color: AppColors.navyMid.withOpacity(0.06))
          : null,
      children: [
        cell(label),
        _buildCountCell(r['registered_cases'], r['registered_case_ids'],
            'Registered Cases', period, highlight),
        _buildCountCell(r['detected_cases'], r['detected_case_ids'],
            'Detected Cases', period, highlight),
        cell(r['detection_percentage']?.toString() ?? 'N/A'),
        cell('₹${nf.format(r['total_stolen_value'] ?? 0)}'),
        cell('₹${nf.format(recovered ?? 0)}'),
        cell(r['recovery_percentage']?.toString() ?? 'N/A'),
      ],
    );
  }

  /// A case count that opens the list of cases behind it.
  Widget _buildCountCell(
      dynamic count, dynamic rawIds, String title, String period, bool bold) {
    final text = count?.toString() ?? '0';
    final ids =
        rawIds is List ? rawIds.map((e) => e.toString()).toList() : <String>[];
    if (ids.isEmpty) return _buildCell(text, isHeader: bold);

    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Tooltip(
          message: 'Click to view cases',
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () => showReportCasesDialog(
              context,
              title: title,
              subtitle: 'Muddemal • $period',
              caseIds: ids,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.navyMid.withOpacity(0.08),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                    color: AppColors.navyMid.withOpacity(0.25), width: 0.8),
              ),
              child: Text(
                text,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyMid,
                  decoration: TextDecoration.underline,
                  decorationStyle: TextDecorationStyle.dotted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCell(String text, {bool isHeader = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          fontSize: 11,
          fontWeight: isHeader ? FontWeight.w700 : FontWeight.w500,
          color: isHeader ? AppColors.navyMid : AppColors.navyDark,
        ),
      ),
    );
  }
}
