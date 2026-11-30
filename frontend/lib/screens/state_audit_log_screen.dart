// lib/screens/state_audit_log_screen.dart
// State Admin Audit Logs Screen (State-wide security event stream with multi-field search and category filtering).

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/police_hierarchy_helper.dart';

class StateAuditLogScreen extends StatefulWidget {
  const StateAuditLogScreen({super.key});

  @override
  State<StateAuditLogScreen> createState() => _StateAuditLogScreenState();
}

class _StateAuditLogScreenState extends State<StateAuditLogScreen> {
  final ApiService _apiService = ApiService();
  bool _isLoading = true;
  String? _errorMessage;

  List<Map<String, dynamic>> _logs = [];
  String _searchQuery = '';
  String _selectedCategory = 'all';
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _filterScrollCtrl = ScrollController();
  bool _canScrollFilterRight = false;

  final List<Map<String, String>> _categories = [
    {'id': 'all', 'label': 'All Events'},
    {'id': 'auth', 'label': 'Auth & Login'},
    {'id': 'admin', 'label': 'Admin Grants'},
    {'id': 'case', 'label': 'Case Activity'},
    {'id': 'security', 'label': 'Security Alerts'},
  ];

  @override
  void initState() {
    super.initState();
    _filterScrollCtrl.addListener(_updateFilterScrollCue);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _updateFilterScrollCue());
    _fetchAuditLogs();
  }

  void _updateFilterScrollCue() {
    if (!mounted || !_filterScrollCtrl.hasClients) return;
    final pos = _filterScrollCtrl.position;
    final canRight =
        pos.maxScrollExtent > 4 && pos.pixels < pos.maxScrollExtent - 4;
    if (canRight != _canScrollFilterRight) {
      setState(() => _canScrollFilterRight = canRight);
    }
  }

  @override
  void dispose() {
    _filterScrollCtrl.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchAuditLogs() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final endpoint =
          '${ApiConfig.baseUrl}/core/audit-logs/?q=${Uri.encodeComponent(_searchQuery)}&category=$_selectedCategory';
      final response = await _apiService.get(endpoint);
      if (!mounted) return;

      if (response.isSuccess && response.data != null) {
        List rawList = [];
        if (response.data is List) {
          rawList = response.data as List;
        } else if (response.data is Map && response.data['results'] is List) {
          rawList = response.data['results'] as List;
        }

        setState(() {
          _logs = rawList.cast<Map<String, dynamic>>();
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = response.errorMessage ?? 'Failed to load audit logs';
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
    final auth = context.watch<AuthProvider>();
    final role = (auth.roleId).toLowerCase();

    final isStateAdmin = PoliceHierarchyHelper.isStateSuperAdmin(
          auth.designation,
          auth.roleId,
        ) ||
        role == 'state_admin' ||
        role == 'state_super_admin' ||
        role == 'master_admin';
    final isDivAdmin =
        !isStateAdmin && (role == 'division_admin' || role == 'supervisor');
    final isDistrictAdmin =
        !isStateAdmin && !isDivAdmin && (role == 'district_admin');

    final screenTitle = isStateAdmin
        ? 'State Audit Trail & Logs'
        : isDivAdmin
            ? 'Division Audit Trail & Logs'
            : isDistrictAdmin
                ? 'District Audit Trail & Logs'
                : 'Station Audit Trail & Logs';

    final screenSubtitle = isStateAdmin
        ? 'State-wide security event stream (Maharashtra Police HQ)'
        : isDivAdmin
            ? 'Division security stream (${auth.divisionName.isNotEmpty ? auth.divisionName : 'Division Range'})'
            : isDistrictAdmin
                ? 'District security stream (${auth.district.isNotEmpty ? auth.district : 'District Range'})'
                : 'Station security stream (${auth.stationName.isNotEmpty ? auth.stationName : 'Police Station'})';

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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              screenTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: isWide ? 17 : 15.5,
                fontWeight: FontWeight.w700,
                color: AppColors.navyDark,
              ),
            ),
            Text(
              screenSubtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: const Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          if (isWide) ...[
            OutlinedButton.icon(
              onPressed: _fetchAuditLogs,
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
              onPressed: _fetchAuditLogs,
              tooltip: 'Refresh Logs',
            ),
            const SizedBox(width: 4),
          ],
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE2E8F0)),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Search & Filter Bar
              Padding(
                padding: EdgeInsets.fromLTRB(
                  isWide ? 16 : 12,
                  14,
                  isWide ? 16 : 12,
                  8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _searchQuery.isNotEmpty
                              ? AppColors.navyMid
                              : const Color(0xFFE2E8F0),
                          width: _searchQuery.isNotEmpty ? 1.5 : 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color:
                                const Color(0xFF0F172A).withValues(alpha: 0.04),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: TextField(
                        controller: _searchController,
                        textAlignVertical: TextAlignVertical.center,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (val) {
                          _searchQuery = val;
                          _fetchAuditLogs();
                        },
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.navyDark,
                        ),
                        decoration: InputDecoration(
                          hintText: isWide
                              ? 'Search event, officer name, email, IP or action...'
                              : 'Search events, officers, IP...',
                          hintStyle: GoogleFonts.poppins(
                            fontSize: 13,
                            color: const Color(0xFF94A3B8),
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: _searchQuery.isNotEmpty
                                ? AppColors.navyMid
                                : const Color(0xFF64748B),
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 42,
                          ),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: Material(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(8),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () {
                                        _searchController.clear();
                                        _searchQuery = '';
                                        _fetchAuditLogs();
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
                                )
                              : null,
                          suffixIconConstraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 28,
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          isDense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 11),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    NotificationListener<ScrollMetricsNotification>(
                      onNotification: (_) {
                        WidgetsBinding.instance.addPostFrameCallback(
                            (_) => _updateFilterScrollCue());
                        return false;
                      },
                      child: Stack(
                        alignment: Alignment.centerRight,
                        children: [
                          SingleChildScrollView(
                            controller: _filterScrollCtrl,
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            padding: EdgeInsets.only(
                              right: _canScrollFilterRight ? 36 : 0,
                            ),
                            child: Row(
                              children: _categories.map((cat) {
                                final isSelected =
                                    _selectedCategory == cat['id'];
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: Material(
                                    color: isSelected
                                        ? AppColors.navyMid
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(999),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: () {
                                        setState(() =>
                                            _selectedCategory = cat['id']!);
                                        _fetchAuditLogs();
                                      },
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 140),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 13,
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: isSelected
                                                ? AppColors.navyMid
                                                : const Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        child: Text(
                                          cat['label']!,
                                          style: GoogleFonts.poppins(
                                            fontSize: 12,
                                            fontWeight: isSelected
                                                ? FontWeight.w600
                                                : FontWeight.w500,
                                            color: isSelected
                                                ? Colors.white
                                                : const Color(0xFF475569),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          if (_canScrollFilterRight)
                            Positioned(
                              right: 0,
                              top: 0,
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.only(left: 16),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                    colors: [
                                      const Color(0xFFF8FAFC)
                                          .withValues(alpha: 0),
                                      const Color(0xFFF8FAFC),
                                      const Color(0xFFF8FAFC),
                                    ],
                                  ),
                                ),
                                child: Center(
                                  child: Tooltip(
                                    message: 'More event filters',
                                    child: Material(
                                      color: Colors.white,
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: () {
                                          if (!_filterScrollCtrl.hasClients) {
                                            return;
                                          }
                                          final target =
                                              (_filterScrollCtrl.offset + 160)
                                                  .clamp(
                                            0.0,
                                            _filterScrollCtrl
                                                .position.maxScrollExtent,
                                          );
                                          _filterScrollCtrl.animateTo(
                                            target,
                                            duration: const Duration(
                                                milliseconds: 240),
                                            curve: Curves.easeOut,
                                          );
                                        },
                                        child: Container(
                                          width: 28,
                                          height: 28,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: const Color(0xFFE2E8F0),
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: const Color(0xFF0F172A)
                                                    .withValues(alpha: 0.06),
                                                blurRadius: 4,
                                              ),
                                            ],
                                          ),
                                          child: const Icon(
                                            Icons.chevron_right_rounded,
                                            size: 18,
                                            color: AppColors.navyMid,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: _isLoading
                    ? _buildLoadingSkeleton()
                    : _errorMessage != null
                        ? _buildErrorView()
                        : _logs.isEmpty
                            ? _buildEmptyState(
                                'No audit log records match your current filters.',
                              )
                            : ListView.builder(
                                padding: EdgeInsets.fromLTRB(
                                  isWide ? 16 : 12,
                                  6,
                                  isWide ? 16 : 12,
                                  16,
                                ),
                                itemCount: _logs.length,
                                itemBuilder: (ctx, idx) =>
                                    _buildAuditCard(_logs[idx], isWide: isWide),
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 6,
      itemBuilder: (_, __) => Container(
        height: 76,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
                    width: 240,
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
    );
  }

  String _formatEventLabel(String raw) {
    if (!raw.contains('_')) return raw;
    return raw
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => w.toUpperCase() == 'IRAD'
            ? 'IRAD'
            : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  Widget _buildAuditCard(Map<String, dynamic> log, {required bool isWide}) {
    final event = _formatEventLabel(
      log['event']?.toString() ?? 'Security Event',
    );
    final userName =
        log['user_name']?.toString() ?? log['uid']?.toString() ?? 'System User';
    final role = log['user_role']?.toString() ?? 'Officer';
    final details = log['action_details']?.toString() ?? '';
    final category = log['category']?.toString() ?? 'general';
    final station = log['station_name']?.toString() ?? '';
    final district = log['district_name']?.toString() ?? '';
    final createdAt = log['created_at']?.toString() ?? '';

    String formattedDate = '';
    if (createdAt.isNotEmpty) {
      try {
        final dt = DateTime.parse(createdAt).toLocal();
        formattedDate = DateFormat('dd MMM yyyy, hh:mm a').format(dt);
      } catch (_) {
        formattedDate = createdAt;
      }
    }

    String locationLabel = 'State Jurisdiction';
    if (station.isNotEmpty && district.isNotEmpty) {
      locationLabel = '$station • $district';
    } else if (station.isNotEmpty) {
      locationLabel = station;
    } else if (district.isNotEmpty) {
      locationLabel = 'District: $district';
    }

    Color catColor = AppColors.navyMid;
    IconData catIcon = Icons.security_rounded;
    if (category == 'auth') {
      catColor = AppColors.navyMid;
      catIcon = Icons.lock_clock_rounded;
    } else if (category == 'admin') {
      catColor = const Color(0xFF6D28D9);
      catIcon = Icons.admin_panel_settings_rounded;
    } else if (category == 'case') {
      catColor = const Color(0xFF0F766E);
      catIcon = Icons.folder_shared_rounded;
    } else if (category == 'security') {
      catColor = const Color(0xFFDC2626);
      catIcon = Icons.warning_amber_rounded;
    }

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
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => _showAuditDetails(log),
          borderRadius: BorderRadius.circular(14),
          hoverColor: const Color(0xFFF8FAFC),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: catColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(catIcon, color: catColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isWide)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                event,
                                style: GoogleFonts.poppins(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.navyDark,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (formattedDate.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              _timestampPill(formattedDate),
                            ],
                          ],
                        )
                      else
                        Text(
                          event,
                          style: GoogleFonts.poppins(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navyDark,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      const SizedBox(height: 2),
                      Text(
                        '$userName ($role) • $locationLabel',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF475569),
                        ),
                        maxLines: isWide ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          details,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                      if (!isWide && formattedDate.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _timestampPill(formattedDate),
                            const Spacer(),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: Color(0xFF94A3B8),
                            ),
                          ],
                        ),
                      ],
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

  Widget _timestampPill(String formattedDate) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        formattedDate,
        style: GoogleFonts.poppins(
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF64748B),
        ),
      ),
    );
  }

  void _showAuditDetails(Map<String, dynamic> log) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Audit Event Details',
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyDark,
                ),
              ),
              const SizedBox(height: 12),
              _dialogRow('Event:', log['event']?.toString() ?? 'N/A'),
              _dialogRow('Category:', log['category']?.toString() ?? 'N/A'),
              _dialogRow('User:', '${log['user_name']} (${log['user_role']})'),
              _dialogRow('Email:', log['user_email']?.toString() ?? 'N/A'),
              _dialogRow(
                'Location:',
                '${log['station_name'] ?? ''} ${log['district_name'] ?? ''}',
              ),
              _dialogRow(
                'IP Address:',
                log['ip_address']?.toString() ?? '127.0.0.1',
              ),
              _dialogRow('Timestamp:', log['created_at']?.toString() ?? 'N/A'),
              if ((log['action_details']?.toString() ?? '').isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Action Summary:',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  log['action_details'].toString(),
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Colors.grey.shade800,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dialogRow(String label, String val) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              val,
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: AppColors.navyDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String msg) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.history_toggle_off_rounded,
              size: 48,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 12),
            Text(
              msg,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: Colors.grey.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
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
            _errorMessage!,
            style: GoogleFonts.poppins(fontSize: 13, color: AppColors.navyDark),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _fetchAuditLogs,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navyDark,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
