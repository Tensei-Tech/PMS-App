// lib/screens/state_admin_hierarchy_screen.dart
// Unified State Admin Hierarchy Directory (Divisions, Districts, & Police Stations).

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../constants/app_constants.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/keyboard_grid_navigator.dart';
import '../widgets/officer_details_dialog.dart';

class StateAdminHierarchyScreen extends StatefulWidget {
  const StateAdminHierarchyScreen({super.key});

  @override
  State<StateAdminHierarchyScreen> createState() =>
      _StateAdminHierarchyScreenState();
}

class _StateAdminHierarchyScreenState extends State<StateAdminHierarchyScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _apiService = ApiService();

  bool _isLoading = true;
  String? _errorMessage;

  List<Map<String, dynamic>> _divisions = [];
  List<Map<String, dynamic>> _districts = [];
  List<Map<String, dynamic>> _cities = [];
  List<Map<String, dynamic>> _stations = [];
  String _stationSearchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _stationSearchFocus = FocusNode();
  final ScrollController _stationScroll = ScrollController();
  final GridKeyboardController _stationKeyboard = GridKeyboardController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _fetchHierarchyDirectory();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _stationSearchFocus.dispose();
    _stationScroll.dispose();
    _stationKeyboard.dispose();
    super.dispose();
  }

  Future<void> _fetchHierarchyDirectory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await _apiService.get(
        ApiConfig.hierarchyDirectory,
        timeout: ApiConstants.longReceiveTimeout,
      );
      if (!mounted) return;

      if (response.isSuccess && response.data is Map) {
        final data = response.data as Map<String, dynamic>;
        setState(() {
          _divisions =
              (data['divisions'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _districts =
              (data['districts'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _cities =
              (data['cities'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _stations =
              (data['stations'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage =
              response.errorMessage ?? 'Failed to load state admin hierarchy';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 760;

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
          'State Admin Directory',
          style: GoogleFonts.poppins(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.navyDark,
          ),
        ),
        actions: [
          if (isWide) ...[
            OutlinedButton.icon(
              onPressed: _fetchHierarchyDirectory,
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
              icon: const Icon(
                Icons.refresh_rounded,
                color: AppColors.navyDark,
                size: 20,
              ),
              onPressed: _fetchHierarchyDirectory,
              tooltip: 'Refresh Directory',
            ),
            const SizedBox(width: 4),
          ],
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(54),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              isWide ? 16 : 12,
              4,
              isWide ? 16 : 12,
              10,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                bottom: BorderSide(color: Color(0xFFE2E8F0)),
              ),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Align(
                  alignment: isWide ? Alignment.centerLeft : Alignment.center,
                  child: AnimatedBuilder(
                    animation: _tabController,
                    builder: (context, _) {
                      final idx = _tabController.index;
                      final tabs = [
                        _buildTabPill(
                          icon: Icons.map_outlined,
                          label: 'Districts',
                          count: _districts.length,
                          isSelected: idx == 0,
                          showIcon: isWide,
                          onTap: () => _tabController.animateTo(0),
                        ),
                        _buildTabPill(
                          icon: Icons.apartment_rounded,
                          label: 'Cities',
                          count: _cities.length,
                          isSelected: idx == 1,
                          showIcon: isWide,
                          onTap: () => _tabController.animateTo(1),
                        ),
                        _buildTabPill(
                          icon: Icons.location_city_rounded,
                          label: 'Divisions',
                          count: _divisions.length,
                          isSelected: idx == 2,
                          showIcon: isWide,
                          onTap: () => _tabController.animateTo(2),
                        ),
                        _buildTabPill(
                          icon: Icons.local_police_outlined,
                          label: 'Stations',
                          count: _stations.length,
                          isSelected: idx == 3,
                          showIcon: isWide,
                          onTap: () => _tabController.animateTo(3),
                        ),
                      ];

                      return Container(
                        width: isWide ? null : double.infinity,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: isWide
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var i = 0; i < tabs.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 2),
                                    tabs[i],
                                  ],
                                ],
                              )
                            : Row(
                                children: [
                                  for (var i = 0; i < tabs.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 2),
                                    Expanded(child: tabs[i]),
                                  ],
                                ],
                              ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: _isLoading
          ? _buildLoadingSkeleton()
          : _errorMessage != null
              ? _buildErrorView()
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildDistrictsTab(),
                    _buildCitiesTab(),
                    _buildDivisionsTab(),
                    _buildStationsTab(),
                  ],
                ),
    );
  }

  Widget _buildTabPill({
    required IconData icon,
    required String label,
    required int count,
    required bool isSelected,
    required bool showIcon,
    required VoidCallback onTap,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(
            horizontal: showIcon ? 12 : 4,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.navyMid : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showIcon) ...[
                    Icon(
                      icon,
                      size: 15,
                      color:
                          isSelected ? Colors.white : const Color(0xFF64748B),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    '$label ($count)',
                    maxLines: 1,
                    style: GoogleFonts.poppins(
                      fontSize: showIcon ? 12 : 11,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color:
                          isSelected ? Colors.white : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: 6,
          itemBuilder: (_, __) => Container(
            height: 68,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 180,
                        height: 13,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 110,
                        height: 10,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 44,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage ?? 'An error occurred',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: AppColors.navyDark,
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _fetchHierarchyDirectory,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navyDark,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHierarchyExpansionCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required int adminCount,
    required String emptyMessage,
    required List<Map<String, dynamic>> admins,
    required String roleLabel,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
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
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          collapsedShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          title: Row(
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
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: adminCount > 0
                      ? const Color(0xFFEEF2FF)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$adminCount Admin${adminCount == 1 ? '' : 's'}',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: adminCount > 0
                        ? AppColors.navyMid
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: const Color(0xFF64748B),
              ),
            ),
          ),
          children: [
            if (admins.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Text(
                  emptyMessage,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: const Color(0xFF94A3B8),
                  ),
                ),
              )
            else
              Column(
                children: admins
                    .map(
                      (admin) => _buildAdminTile(admin, roleLabel: roleLabel),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }

  // ── 1. DIVISIONS TAB VIEW ──
  Widget _buildDivisionsTab() {
    if (_divisions.isEmpty) {
      return _buildEmptyState(
          'No Division Admins yet. Create one from Admin Panel → Create Sub-Admin.');
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _divisions.length,
          itemBuilder: (context, index) {
            final div = _divisions[index];
            final name = div['name'] ?? 'Division';
            final district = (div['district'] ?? '').toString();
            final stations = (div['stations'] as List?)?.cast<String>() ?? [];
            final admins =
                (div['admins'] as List?)?.cast<Map<String, dynamic>>() ?? [];

            return _buildHierarchyExpansionCard(
              icon: Icons.location_city_rounded,
              iconColor: AppColors.navyMid,
              title: name,
              subtitle: [
                if (district.isNotEmpty) district,
                if (stations.isNotEmpty)
                  '${stations.length} station(s): ${stations.join(', ')}',
              ].join(' • '),
              adminCount: admins.length,
              emptyMessage: 'No Division Admin assigned to this Division.',
              admins: admins,
              roleLabel: 'Division Admin',
            );
          },
        ),
      ),
    );
  }

  // ── 2. DISTRICTS TAB VIEW ──
  Widget _buildDistrictsTab() {
    if (_districts.isEmpty) {
      return _buildEmptyState('No Districts found in system.');
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _districts.length,
          itemBuilder: (context, index) {
            final dist = _districts[index];
            final name = dist['name'] ?? 'District';
            final divName = dist['division_name'] ?? '';
            final admins =
                (dist['admins'] as List?)?.cast<Map<String, dynamic>>() ?? [];

            return _buildHierarchyExpansionCard(
              icon: Icons.map_rounded,
              iconColor: AppColors.navyMid,
              title: name,
              subtitle: divName.isNotEmpty
                  ? 'Division: $divName'
                  : 'District command jurisdiction',
              adminCount: admins.length,
              emptyMessage: 'No District Admin assigned to this District.',
              admins: admins,
              roleLabel: 'District Admin',
            );
          },
        ),
      ),
    );
  }

  // ── 3. CITIES TAB VIEW ──
  Widget _buildCitiesTab() {
    if (_cities.isEmpty) {
      return _buildEmptyState(
          'No City Admins yet. Create one from Admin Panel → Create Sub-Admin.');
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _cities.length,
          itemBuilder: (context, index) {
            final city = _cities[index];
            final name = city['name'] ?? 'City';
            final admins =
                (city['admins'] as List?)?.cast<Map<String, dynamic>>() ?? [];

            return _buildHierarchyExpansionCard(
              icon: Icons.apartment_rounded,
              iconColor: const Color(0xFF0F766E),
              title: name,
              subtitle: '${admins.length} City Admin(s) assigned',
              adminCount: admins.length,
              emptyMessage: 'No City Admin assigned to this City.',
              admins: admins,
              roleLabel: 'City Admin',
            );
          },
        ),
      ),
    );
  }

  // ── 4. STATIONS TAB VIEW ──
  Widget _buildStationsTab() {
    final isWide = MediaQuery.of(context).size.width >= 760;
    final filtered = _stations.where((st) {
      final name = (st['name'] ?? '').toString().toLowerCase();
      final dist = (st['district'] ?? '').toString().toLowerCase();
      final query = _stationSearchQuery.toLowerCase().trim();
      return name.contains(query) || dist.contains(query);
    }).toList();

    final cols = isWide ? 2 : 1;
    _stationKeyboard.updateMetrics(
      itemCount: filtered.length,
      crossAxisCount: cols,
      scrollController: _stationScroll,
      itemExtent: isWide ? 86 : null,
      mainAxisSpacing: 10,
      topPadding: 4,
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Column(
          children: [
            // Unified Station Search Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Container(
                height: 42,
                padding: const EdgeInsets.only(left: 12, right: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _stationSearchQuery.isNotEmpty
                        ? AppColors.navyMid
                        : const Color(0xFFE2E8F0),
                    width: _stationSearchQuery.isNotEmpty ? 1.5 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: _stationSearchQuery.isNotEmpty
                          ? AppColors.navyMid
                          : const Color(0xFF64748B),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Focus(
                        skipTraversal: true,
                        canRequestFocus: false,
                        onKeyEvent: (_, event) =>
                            _stationKeyboard.handleSearchKeyEvent(event),
                        child: TextField(
                          controller: _searchController,
                          focusNode: _stationSearchFocus,
                          textAlignVertical: TextAlignVertical.center,
                          onChanged: (val) =>
                              setState(() => _stationSearchQuery = val),
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.navyDark,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Search police stations or districts...',
                            hintStyle: GoogleFonts.poppins(
                              fontSize: 13,
                              color: const Color(0xFF94A3B8),
                            ),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ),
                    if (_stationSearchQuery.isNotEmpty)
                      Material(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            _searchController.clear();
                            setState(() => _stationSearchQuery = '');
                          },
                          child: const SizedBox(
                            width: 28,
                            height: 28,
                            child: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? _buildEmptyState(
                      _stationSearchQuery.isEmpty
                          ? 'No Police Stations found.'
                          : 'No stations match "$_stationSearchQuery".',
                    )
                  : Focus(
                      skipTraversal: true,
                      canRequestFocus: false,
                      onKeyEvent: (_, event) => _stationKeyboard.handleKeyEvent(
                        event,
                        exitTopFocus: _stationSearchFocus,
                        allowEntryFromOutside: true,
                        onActivate: (i) {
                          if (i >= 0 && i < filtered.length) {
                            final head =
                                filtered[i]['head'] as Map<String, dynamic>?;
                            if (head != null) _showOfficer(head);
                          }
                        },
                      ),
                      child: isWide
                          ? GridView.builder(
                              controller: _stationScroll,
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisExtent: 86,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 12,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) =>
                                  _buildStationCard(
                                filtered[index],
                                focusNode: _stationKeyboard.focusNodeFor(index),
                              ),
                            )
                          : ListView.builder(
                              controller: _stationScroll,
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _buildStationCard(
                                  filtered[index],
                                  focusNode:
                                      _stationKeyboard.focusNodeFor(index),
                                ),
                              ),
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStationCard(
    Map<String, dynamic> st, {
    FocusNode? focusNode,
  }) {
    final name = (st['name'] ?? 'Police Station').toString();
    final dist = (st['district'] ?? '').toString();
    final head = st['head'] as Map<String, dynamic>?;
    final isAssigned = head != null;
    final statusColor =
        isAssigned ? const Color(0xFF15803D) : const Color(0xFF475569);
    final statusBg =
        isAssigned ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9);

    Widget buildCard(bool focused) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: focused ? AppColors.navyMid : const Color(0xFFE2E8F0),
            width: focused ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: focused
                  ? AppColors.navyMid.withValues(alpha: 0.12)
                  : const Color(0xFF0F172A).withValues(alpha: 0.04),
              blurRadius: focused ? 10 : 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            focusNode: focusNode,
            borderRadius: BorderRadius.circular(14),
            onTap: head == null ? null : () => _showOfficer(head),
            hoverColor: head == null ? null : const Color(0xFFF8FAFC),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F766E).withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.local_police_rounded,
                      color: Color(0xFF0F766E),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navyDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (dist.isNotEmpty) dist,
                            if (head != null)
                              '${head['name']} (${head['designation']})',
                          ].join(' • '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isAssigned ? 'Assigned' : 'Unassigned',
                          style: GoogleFonts.poppins(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (focusNode == null) return buildCard(false);
    return ListenableBuilder(
      listenable: focusNode,
      builder: (_, __) => buildCard(focusNode.hasFocus),
    );
  }

  /// Shows an officer's profile and assignment (read-only).
  void _showOfficer(Map<String, dynamic> officer) {
    OfficerDetailsDialog.show(context, officerData: officer);
  }

  Widget _buildAdminTile(
    Map<String, dynamic> admin, {
    required String roleLabel,
  }) {
    final name = admin['name'] ?? 'Officer';
    final desig = admin['designation'] ?? roleLabel;
    final badge = admin['badge_number'] ?? '';
    final phone = admin['phone'] ?? '';
    final status = admin['account_status'] ?? 'active';

    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFF1F5F9))),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          onTap: () => _showOfficer(admin),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          leading: CircleAvatar(
            radius: 14,
            backgroundColor: AppColors.navyDark.withValues(alpha: 0.1),
            child: const Icon(
              Icons.person_rounded,
              size: 16,
              color: AppColors.navyDark,
            ),
          ),
          title: Text(
            '$name ($desig)',
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.navyDark,
            ),
          ),
          subtitle: Text(
            'Badge: ${badge.isNotEmpty ? badge : "N/A"} • Phone: ${phone.isNotEmpty ? phone : "N/A"}',
            style: GoogleFonts.poppins(
              fontSize: 10.5,
              color: Colors.grey.shade600,
            ),
          ),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: status == 'active'
                  ? const Color(0xFFECFDF5)
                  : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              status.toUpperCase(),
              style: GoogleFonts.poppins(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: status == 'active'
                    ? const Color(0xFF15803D)
                    : const Color(0xFF475569),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.folder_open_rounded,
              size: 48,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
