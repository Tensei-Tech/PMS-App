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
  ScrollController? _filterScrollCtrl;
  bool _canScrollFilterRight = false;
  bool? _canScrollFilterLeft;

  ScrollController get _filterCtrl => _filterScrollCtrl ??= ScrollController()
    ..addListener(_updateFilterScrollCue);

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
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _updateFilterScrollCue());
    _fetchAuditLogs();
  }

  void _updateFilterScrollCue() {
    final ctrl = _filterScrollCtrl;
    if (!mounted || ctrl == null || !ctrl.hasClients) return;
    final pos = ctrl.position;
    final canRight =
        pos.maxScrollExtent > 4 && pos.pixels < pos.maxScrollExtent - 4;
    final canLeft = pos.maxScrollExtent > 4 && pos.pixels > 4;
    if (canRight != _canScrollFilterRight || canLeft != _canScrollFilterLeft) {
      setState(() {
        _canScrollFilterRight = canRight;
        _canScrollFilterLeft = canLeft;
      });
    }
  }

  void _centerSelectedPill(BuildContext pillCtx) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 240);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!pillCtx.mounted) return;
      Scrollable.ensureVisible(
        pillCtx,
        alignment: 0.5,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _filterScrollCtrl?.dispose();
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
                            controller: _filterCtrl,
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            padding: EdgeInsets.only(
                              right: _canScrollFilterRight ? 36 : 0,
                            ),
                            child: Row(
                              children: _categories.map((cat) {
                                final isSelected =
                                    _selectedCategory == cat['id'];
                                return Builder(
                                  builder: (pillCtx) => Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Material(
                                      color: isSelected
                                          ? AppColors.navyMid
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(999),
                                      child: InkWell(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        onTap: () {
                                          setState(() =>
                                              _selectedCategory = cat['id']!);
                                          _centerSelectedPill(pillCtx);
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
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          if (_canScrollFilterLeft ?? false)
                            Positioned(
                              left: 0,
                              top: 0,
                              bottom: 0,
                              child: IgnorePointer(
                                child: Container(
                                  width: 24,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.centerLeft,
                                      end: Alignment.centerRight,
                                      colors: [
                                        const Color(0xFFF8FAFC),
                                        const Color(0xFFF8FAFC)
                                            .withValues(alpha: 0),
                                      ],
                                    ),
                                  ),
                                ),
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
                                          if (!_filterCtrl.hasClients) {
                                            return;
                                          }
                                          final target =
                                              (_filterCtrl.offset + 160).clamp(
                                            0.0,
                                            _filterCtrl
                                                .position.maxScrollExtent,
                                          );
                                          _filterCtrl.animateTo(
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

  String _formatTimestamp(String raw) {
    if (raw.trim().isEmpty) return '';
    try {
      final dt = DateTime.parse(raw).toLocal();
      return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
    } catch (_) {
      return raw;
    }
  }

  String _formatLocation(Map<String, dynamic> log) {
    final station = (log['station_name']?.toString() ?? '').trim();
    final district = (log['district_name']?.toString() ?? '').trim();
    if (station.isNotEmpty && district.isNotEmpty) {
      return '$station • $district';
    }
    if (station.isNotEmpty) return station;
    if (district.isNotEmpty) return 'District: $district';
    return 'State Jurisdiction';
  }

  (Color, IconData) _categoryStyle(String category) {
    switch (category) {
      case 'auth':
        return (AppColors.navyMid, Icons.lock_clock_rounded);
      case 'admin':
        return (const Color(0xFF6D28D9), Icons.admin_panel_settings_rounded);
      case 'case':
        return (const Color(0xFF0F766E), Icons.folder_shared_rounded);
      case 'security':
        return (const Color(0xFFDC2626), Icons.warning_amber_rounded);
      default:
        return (AppColors.navyMid, Icons.security_rounded);
    }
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
    final formattedDate = _formatTimestamp(log['created_at']?.toString() ?? '');
    final locationLabel = _formatLocation(log);
    final (catColor, catIcon) = _categoryStyle(category);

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
                            Flexible(child: _timestampPill(formattedDate)),
                            const SizedBox(width: 8),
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
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.poppins(
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF64748B),
        ),
      ),
    );
  }

  void _showAuditDetails(Map<String, dynamic> log) {
    final category = (log['category']?.toString() ?? 'general').trim();
    final (catColor, catIcon) = _categoryStyle(category);
    final eventLabel = _formatEventLabel(
      log['event']?.toString() ?? 'Security Event',
    );
    final userName = (log['user_name']?.toString() ?? '').trim();
    final userRole = (log['user_role']?.toString() ?? '').trim();
    final userDisplay = userName.isNotEmpty && userRole.isNotEmpty
        ? '$userName ($userRole)'
        : (userName.isNotEmpty ? userName : 'System User');
    final email = (log['user_email']?.toString() ?? '').trim();
    final ipAddress = (log['ip_address']?.toString() ?? '').trim();
    final timestamp = _formatTimestamp(log['created_at']?.toString() ?? '');
    final summary = (log['action_details']?.toString() ?? '').trim();

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: catColor.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(catIcon, color: catColor, size: 17),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Audit Event Details',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navyDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                const SizedBox(height: 10),
                _dialogRow('Event', eventLabel),
                _dialogRow(
                  'Category',
                  category.isEmpty
                      ? 'General'
                      : '${category[0].toUpperCase()}${category.substring(1)}',
                ),
                _dialogRow('User', userDisplay),
                if (email.isNotEmpty) _dialogRow('Email', email),
                _dialogRow('Location', _formatLocation(log)),
                if (ipAddress.isNotEmpty) _dialogRow('IP Address', ipAddress),
                if (timestamp.isNotEmpty) _dialogRow('Timestamp', timestamp),
                if (summary.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Action Summary',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          summary,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: AppColors.navyDark,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.navyDark,
                      minimumSize: const Size(64, 38),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      'Close',
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dialogRow(String label, String val) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF64748B),
              ),
            ),
          ),
          Expanded(
            child: Text(
              val,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w500,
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
