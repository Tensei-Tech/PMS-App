// lib/screens/station_officers_screen.dart
// Station Command Panel -> Station Officers: every officer the Station Head
// created on the Create Officers page, newest first, laid out like the
// Division Directory. Filter by All / Active / Pending; a pending officer
// is approved right on its row. Tapping a row shows the officer (read-only).

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/officer_details_dialog.dart';

enum StationOfficerFilter { all, active, pending }

class StationOfficersScreen extends StatefulWidget {
  const StationOfficersScreen({super.key});

  @override
  State<StationOfficersScreen> createState() => _StationOfficersScreenState();
}

class _StationOfficersScreenState extends State<StationOfficersScreen> {
  static const _approveGreen = Color(0xFF2E7D32);

  final _api = ApiService();
  List<Map<String, dynamic>> _officers = [];
  bool _loading = true;
  String? _error;
  StationOfficerFilter _filter = StationOfficerFilter.all;
  final Set<String> _approving = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  static bool _isActive(Map<String, dynamic> o) =>
      o['account_status'] == 'active';
  static bool _isInactive(Map<String, dynamic> o) =>
      o['account_status'] == 'inactive';
  static bool _isPending(Map<String, dynamic> o) =>
      !_isActive(o) && !_isInactive(o);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await _api.get(ApiConfig.authStationCreatedOfficers);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.isSuccess && res.data is List) {
        _officers = [
          for (final o in res.data as List)
            if (o is Map) Map<String, dynamic>.from(o)
        ];
      } else {
        _error = res.errorMessage ?? 'Could not load your officers.';
      }
    });
  }

  Future<void> _approve(Map<String, dynamic> officer) async {
    final uid = officer['uid']?.toString() ?? '';
    if (uid.isEmpty) return;
    setState(() => _approving.add(uid));
    final res = await _api.approveOrRejectOfficer(uid, action: 'approve');
    if (!mounted) return;
    setState(() {
      _approving.remove(uid);
      if (res.isSuccess) officer['account_status'] = 'active';
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(res.isSuccess
          ? '${officer['name'] ?? 'Officer'} is now active.'
          : res.errorMessage ?? 'Could not approve.'),
      backgroundColor: res.isSuccess ? _approveGreen : AppColors.dangerRed,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final station =
        auth.stationName.isNotEmpty ? auth.stationName : 'Police Station';
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('All officers and staff',
                style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white)),
            Text(station,
                style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    color: AppColors.goldLight,
                    fontWeight: FontWeight.w500)),
          ],
        ),
        backgroundColor: AppColors.navyDark,
        elevation: 0,
        toolbarHeight: 52,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded,
                color: AppColors.goldLight, size: 20),
            onPressed: _load,
            tooltip: 'Refresh',
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(40),
          child: Padding(
            padding: const EdgeInsets.only(left: 16, right: 16, bottom: 10),
            child: Row(children: [
              const Icon(Icons.groups_rounded,
                  size: 18, color: AppColors.goldLight),
              const SizedBox(width: 8),
              Text(
                _loading ? 'Officers' : 'Officers (${_officers.length})',
                style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.goldLight),
              ),
            ]),
          ),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.navyDark))
          : _error != null
              ? _errorView()
              : _list(),
    );
  }

  Widget _list() {
    if (_officers.isEmpty) {
      return _emptyView(
          'You haven\'t created any officers yet.\nUse Create Officers to add them.');
    }
    final active = _officers.where(_isActive).length;
    final pending = _officers.where(_isPending).length;
    final shown = _officers.where((o) {
      switch (_filter) {
        case StationOfficerFilter.all:
          return true;
        case StationOfficerFilter.active:
          return _isActive(o);
        case StationOfficerFilter.pending:
          return _isPending(o);
      }
    }).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            _chip(StationOfficerFilter.all, 'All', _officers.length),
            _chip(StationOfficerFilter.active, 'Active', active),
            _chip(StationOfficerFilter.pending, 'Pending', pending),
          ]),
          const SizedBox(height: 10),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  _filter == StationOfficerFilter.pending
                      ? 'No officers waiting for approval.'
                      : 'No active officers yet.',
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: Colors.grey.shade700),
                ),
              ),
            )
          else
            for (final o in shown) _officerCard(o),
        ],
      ),
    );
  }

  Widget _chip(StationOfficerFilter f, String label, int count) {
    final selected = _filter == f;
    return ChoiceChip(
      label: Text('$label $count'),
      selected: selected,
      onSelected: (_) => setState(() => _filter = f),
      showCheckmark: false,
      labelStyle: GoogleFonts.poppins(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: selected ? Colors.white : AppColors.navyDark,
      ),
      selectedColor: AppColors.navyDark,
      backgroundColor: Colors.white,
      side: const BorderSide(color: Color(0xFFE2E8F0)),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _officerCard(Map<String, dynamic> o) {
    final name = o['name']?.toString() ?? '';
    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    final rank = o['designation']?.toString() ?? '';
    final badge = o['badge_number']?.toString() ?? '';
    final sub = [rank, if (badge.isNotEmpty) 'Buckle $badge']
        .where((v) => v.isNotEmpty)
        .join(' · ');
    final phone = o['phone']?.toString() ?? '';
    final uid = o['uid']?.toString() ?? '';
    final active = _isActive(o);
    final inactive = _isInactive(o);

    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => OfficerDetailsDialog.show(
          context,
          officerData: o,
          manageable: true,
          headDesignation: context.read<AuthProvider>().designation,
          onChanged: (updated) => setState(() => o.addAll(updated)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: Colors.teal.shade50,
              child: Text(initials,
                  style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.teal.shade700)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navyDark)),
                  if (sub.isNotEmpty)
                    Text(sub,
                        style: GoogleFonts.poppins(
                            fontSize: 10.5, color: Colors.grey.shade700)),
                  if (phone.isNotEmpty)
                    Row(children: [
                      Icon(Icons.phone_rounded,
                          size: 11, color: Colors.grey.shade600),
                      const SizedBox(width: 3),
                      Text(phone,
                          style: GoogleFonts.poppins(
                              fontSize: 10.5, color: Colors.grey.shade600)),
                    ]),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (active)
              _statusTag(
                  'Active', const Color(0xFFE8F5E9), const Color(0xFF1B5E20))
            else if (inactive)
              _statusTag('Deactivated', const Color(0xFFFEF2F2),
                  const Color(0xFFB91C1C))
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _statusTag('Pending approval', const Color(0xFFFFF3E0),
                      Colors.orange.shade900),
                  const SizedBox(height: 6),
                  FilledButton.icon(
                    onPressed:
                        _approving.contains(uid) ? null : () => _approve(o),
                    style: FilledButton.styleFrom(
                      backgroundColor: _approveGreen,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 28),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6)),
                    ),
                    icon: _approving.contains(uid)
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check_rounded, size: 14),
                    label: Text('Approve',
                        style: GoogleFonts.poppins(
                            fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
          ]),
        ),
      ),
    );
  }

  Widget _statusTag(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
        child: Text(text,
            style: GoogleFonts.poppins(
                fontSize: 10.5, fontWeight: FontWeight.w600, color: fg)),
      );

  Widget _emptyView(String msg) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.group_off_rounded,
                size: 44, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(msg,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w500)),
          ]),
        ),
      );

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline_rounded,
                size: 44, color: Colors.redAccent),
            const SizedBox(height: 12),
            Text(_error!,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: 13, color: AppColors.navyDark)),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navyDark,
                foregroundColor: Colors.white,
              ),
            ),
          ]),
        ),
      );
}
