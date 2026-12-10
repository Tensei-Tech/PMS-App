// lib/screens/station_officers_screen.dart
// Station Command Panel -> All officers and staff: every officer the Station
// Head created on the Create Officers page, newest first. Uses the same
// ModernPageShell + card language as the Command Panel and Pending Approvals
// screens. Filter by All / Active / Pending with the segmented bar; a pending
// officer is approved right on its card. Tapping a card opens the officer.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_data_cache.dart';
import '../widgets/modern_page_shell.dart';
import '../widgets/officer_details_dialog.dart';

enum StationOfficerFilter { all, active, pending }

class StationOfficersScreen extends StatefulWidget {
  const StationOfficersScreen({super.key});

  /// Forget the list kept from the last visit.
  @visibleForTesting
  static void clearSaved() {
    _StationOfficersScreenState._savedFor = null;
    _StationOfficersScreenState._saved = null;
  }

  @override
  State<StationOfficersScreen> createState() => _StationOfficersScreenState();
}

class _StationOfficersScreenState extends State<StationOfficersScreen> {
  // Shared look with the Command Panel / Pending Approvals cards.
  static const _border = Color(0xFFE2E8F0);
  static const _radius = 12.0;
  static const _activeFg = Color(0xFF1B5E20);
  static final _pendingColor = Colors.amber.shade800;
  static const _approveGreen = Color(0xFF2E7D32);

  final _api = ApiService();
  List<Map<String, dynamic>> _officers = [];
  bool _loading = true;
  String? _error;

  /// The last list shown, kept for this app session per login (user, state
  /// and station), so reopening the page shows it at once while it refreshes.
  static String? _savedFor;
  static List<Map<String, dynamic>>? _saved;

  static String get _loginKey => AppDataCache.currentScope ?? '';

  void _remember() {
    // Unknown login (no dashboard visit yet): keep nothing.
    if (_loginKey.isEmpty) return;
    _savedFor = _loginKey;
    _saved = [for (final o in _officers) Map<String, dynamic>.from(o)];
  }

  StationOfficerFilter _filter = StationOfficerFilter.all;
  bool? _listView;
  bool get _isListView => _listView ?? false;
  final Set<String> _approving = {};

  @override
  void initState() {
    super.initState();
    final saved =
        _loginKey.isNotEmpty && _savedFor == _loginKey ? _saved : null;
    if (saved != null) {
      _officers = [for (final o in saved) Map<String, dynamic>.from(o)];
      _loading = false;
      _load(quiet: true);
    } else {
      _load();
    }
  }

  static bool _isActive(Map<String, dynamic> o) =>
      o['account_status'] == 'active';
  static bool _isInactive(Map<String, dynamic> o) =>
      o['account_status'] == 'inactive';
  static bool _isPending(Map<String, dynamic> o) =>
      !_isActive(o) && !_isInactive(o);

  /// [quiet]: the saved list is already on screen; refresh it without a
  /// spinner, and keep it if the refresh fails.
  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final res = await _api.get(ApiConfig.authStationCreatedOfficers);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.isSuccess && res.data is List) {
        _error = null;
        _officers = [
          for (final o in res.data as List)
            if (o is Map) Map<String, dynamic>.from(o)
        ];
        _remember();
      } else if (!quiet) {
        _error = res.errorMessage ?? 'Could not load your officers.';
      }
    });
  }

  Future<void> _approve(Map<String, dynamic> officer) async {
    final uid = officer['uid']?.toString() ?? '';
    if (uid.isEmpty || _approving.contains(uid)) return;
    setState(() => _approving.add(uid));
    final res = await _api.approveOrRejectOfficer(uid, action: 'approve');
    if (!mounted) return;
    setState(() {
      _approving.remove(uid);
      if (res.isSuccess) {
        officer['account_status'] = 'active';
        _remember();
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
        res.isSuccess
            ? '${officer['name'] ?? 'Officer'} is now active.'
            : res.errorMessage ?? 'Could not approve.',
        style: GoogleFonts.poppins(),
      ),
      backgroundColor:
          res.isSuccess ? AppColors.successGreen : AppColors.dangerRed,
    ));
  }

  void _openDetails(Map<String, dynamic> o) => OfficerDetailsDialog.show(
        context,
        officerData: o,
        manageable: true,
        headDesignation: context.read<AuthProvider>().designation,
        onChanged: (updated) => setState(() {
          o.addAll(updated);
          _remember();
        }),
      );

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final station =
        auth.stationName.isNotEmpty ? auth.stationName : 'Police Station';
    final pending = _officers.where(_isPending).length;

    return ModernPageShell(
      title: 'All officers and staff',
      heroTitle: station,
      heroSubtitle:
          'Officers and staff you created for this station. Approve pending accounts right here, or tap anyone to view their details.',
      heroIcon: Icons.groups_rounded,
      appBarActions: [
        if (!_loading)
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded, color: AppColors.navyDark),
          ),
        const SizedBox(width: 4),
      ],
      heroTrailing: !_loading && _error == null && _officers.isNotEmpty
          ? _heroPill(
              pending > 0 ? '$pending Pending' : '${_officers.length} Officers')
          : null,
      child: _loading
          ? _stateCard(
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.navyMid),
                ),
              ),
            )
          : _error != null
              ? _emptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load officers',
                  subtitle: _error!,
                  action: FilledButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: Text('Retry',
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600, fontSize: 12.5)),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.navyMid,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                )
              : _officers.isEmpty
                  ? _emptyState(
                      icon: Icons.group_off_rounded,
                      title: 'No officers yet',
                      subtitle:
                          "You haven't created any officers yet. Officers and staff you add from Create Officers will appear here.",
                    )
                  : _content(),
    );
  }

  Widget _content() {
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

    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final stacked = width < 620;
      final cols = width >= 860 ? 3 : (width >= 560 ? 2 : 1);

      final filters = _segmented(
        [
          (StationOfficerFilter.all, 'All', _officers.length),
          (StationOfficerFilter.active, 'Active', active),
          (StationOfficerFilter.pending, 'Pending', pending),
        ],
        expand: stacked,
      );

      final heading = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Officers & staff',
            style: GoogleFonts.poppins(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppColors.navyDark,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            _filter == StationOfficerFilter.all
                ? 'Showing all ${shown.length} '
                    '${shown.length == 1 ? 'person' : 'people'}'
                : _filter == StationOfficerFilter.active
                    ? '${shown.length} active'
                    : '${shown.length} awaiting your approval',
            style: GoogleFonts.poppins(
                fontSize: 11.5, color: AppColors.lightSubText),
          ),
        ],
      );

      final viewButtons = _viewModeButtons();

      final toolbar = stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: heading),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _border),
                      ),
                      child: viewButtons,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                filters,
              ],
            )
          : Row(children: [
              Expanded(child: heading),
              _segmented(
                [
                  (StationOfficerFilter.all, 'All', _officers.length),
                  (StationOfficerFilter.active, 'Active', active),
                  (StationOfficerFilter.pending, 'Pending', pending),
                ],
                expand: false,
                trailing: viewButtons,
              ),
            ]);

      final Widget list;
      if (shown.isEmpty) {
        list = _emptyState(
          icon: Icons.filter_list_off_rounded,
          title: _filter == StationOfficerFilter.pending
              ? 'Nothing pending'
              : 'No active officers yet',
          subtitle: _filter == StationOfficerFilter.pending
              ? 'No officers are waiting for your approval.'
              : 'Approved officers will show up here.',
        );
      } else if (_isListView) {
        list = ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: shown.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, i) => _officerListTile(shown[i], compact: stacked),
        );
      } else {
        const gap = 12.0;
        final rows = <Widget>[];
        for (var i = 0; i < shown.length; i += cols) {
          rows.add(Padding(
            padding: EdgeInsets.only(bottom: i + cols < shown.length ? gap : 0),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var c = 0; c < cols; c++) ...[
                    if (c > 0) const SizedBox(width: gap),
                    Expanded(
                      child: i + c < shown.length
                          ? _officerCard(shown[i + c])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ));
        }
        list = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          toolbar,
          const SizedBox(height: 16),
          list,
        ],
      );
    });
  }

  // ------------------------------------------------------------- widgets

  Widget _heroPill(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
        ),
        child: Text(
          text,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      );

  Widget _viewModeButtons() {
    Widget btn({
      required Key key,
      required IconData icon,
      required String tooltip,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Tooltip(
        message: tooltip,
        child: Material(
          key: key,
          color: selected ? AppColors.navyMid : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          child: InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : AppColors.lightSubText,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn(
          key: const Key('officers-view-grid'),
          icon: Icons.grid_view_rounded,
          tooltip: 'Grid view',
          selected: !_isListView,
          onTap: () => setState(() => _listView = false),
        ),
        const SizedBox(width: 2),
        btn(
          key: const Key('officers-view-list'),
          icon: Icons.view_list_rounded,
          tooltip: 'List view',
          selected: _isListView,
          onTap: () => setState(() => _listView = true),
        ),
      ],
    );
  }

  /// Pill-style segmented filter: "All 3 | Active 2 | Pending 1".
  Widget _segmented(List<(StationOfficerFilter, String, int)> items,
      {required bool expand, Widget? trailing}) {
    Widget seg((StationOfficerFilter, String, int) it) {
      final (f, label, count) = it;
      final selected = _filter == f;
      final accent = f == StationOfficerFilter.pending && count > 0
          ? _pendingColor
          : AppColors.navyMid;
      return Material(
        key: Key('officer-filter-${f.name}'),
        color: selected ? AppColors.navyMid : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: () => setState(() => _filter = f),
          child: Padding(
            padding:
                EdgeInsets.symmetric(horizontal: expand ? 6 : 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : AppColors.navyDark,
                    ),
                  ),
                ),
                SizedBox(width: expand ? 5 : 6),
                Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.2)
                        : accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$count',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            expand ? Expanded(child: seg(items[i])) : seg(items[i]),
          ],
          if (trailing != null) ...[
            Container(
              width: 1,
              height: 20,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              color: _border,
            ),
            trailing,
          ],
        ],
      ),
    );
  }

  ({
    String name,
    String initials,
    String rank,
    String badge,
    String phone,
    String uid,
    bool pending,
    bool busy,
    Color statusColor,
    String statusText,
  }) _officerInfo(Map<String, dynamic> o) {
    final name = (o['name']?.toString() ?? '').trim();
    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    final rank = o['designation']?.toString() ?? '';
    final badge = o['badge_number']?.toString() ?? '';
    final phone = o['phone']?.toString() ?? '';
    final uid = o['uid']?.toString() ?? '';
    final active = _isActive(o);
    final inactive = _isInactive(o);
    final pending = !active && !inactive;
    final busy = _approving.contains(uid);
    final Color statusColor = active
        ? _activeFg
        : inactive
            ? AppColors.dangerRed
            : _pendingColor;
    final String statusText =
        active ? 'Active' : (inactive ? 'Deactivated' : 'Pending approval');

    return (
      name: name,
      initials: initials,
      rank: rank,
      badge: badge,
      phone: phone,
      uid: uid,
      pending: pending,
      busy: busy,
      statusColor: statusColor,
      statusText: statusText,
    );
  }

  Widget _cardShell({required VoidCallback onTap, required Widget child}) =>
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: AppColors.navyDark.withValues(alpha: 0.05),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(onTap: onTap, child: child),
        ),
      );

  Widget _avatar(String initials, {double size = 46, double fontSize = 15}) =>
      Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [AppColors.navyAccent, AppColors.navyMid],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: initials.isEmpty
            ? Icon(Icons.person_rounded, color: Colors.white, size: size * 0.48)
            : Text(
                initials,
                style: GoogleFonts.poppins(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
      );

  Widget _officerListTile(Map<String, dynamic> o, {required bool compact}) {
    final info = _officerInfo(o);
    final meta = [
      if (info.rank.isNotEmpty) info.rank,
      if (info.badge.isNotEmpty) 'Buckle ${info.badge}',
      if (info.phone.isNotEmpty) info.phone,
    ].join('  •  ');

    final approveBtn = FilledButton(
      onPressed: info.busy ? null : () => _approve(o),
      style: FilledButton.styleFrom(
        backgroundColor: _approveGreen,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: info.busy
          ? const SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            )
          : Text(
              'Approve',
              style: GoogleFonts.poppins(
                  fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
    );

    return _cardShell(
      onTap: () => _openDetails(o),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              color: info.statusColor.withValues(alpha: 0.85),
            ),
            Expanded(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    _avatar(info.initials, size: 36, fontSize: 12.5),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                info.name.isEmpty
                                    ? 'Unnamed officer'
                                    : info.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.poppins(
                                  fontSize: 13.5,
                                  height: 1.25,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navyDark,
                                ),
                              ),
                              _statusPill(info.statusText, info.statusColor),
                            ],
                          ),
                          if (meta.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                color: AppColors.lightSubText,
                              ),
                            ),
                          ],
                          if (info.pending && compact) ...[
                            const SizedBox(height: 6),
                            approveBtn,
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (info.pending && !compact) ...[
                      approveBtn,
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right_rounded,
                          size: 18, color: AppColors.navyMid),
                    ] else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!compact && !info.pending) ...[
                            Text(
                              'View details',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.navyMid,
                              ),
                            ),
                            const SizedBox(width: 2),
                          ],
                          const Icon(Icons.chevron_right_rounded,
                              size: 18, color: AppColors.navyMid),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _officerCard(Map<String, dynamic> o) {
    final info = _officerInfo(o);
    final name = info.name;
    final initials = info.initials;
    final rank = info.rank;
    final badge = info.badge;
    final phone = info.phone;
    final pending = info.pending;
    final busy = info.busy;
    final statusColor = info.statusColor;
    final statusText = info.statusText;

    return _cardShell(
      onTap: () => _openDetails(o),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Status accent strip.
          Container(height: 3, color: statusColor.withValues(alpha: 0.85)),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _avatar(initials, size: 38, fontSize: 13),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'Unnamed officer' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 13.5,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navyDark,
                        ),
                      ),
                      const SizedBox(height: 4),
                      _statusPill(statusText, statusColor),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (rank.isNotEmpty)
                  _metaChip(Icons.military_tech_rounded, rank),
                if (badge.isNotEmpty)
                  _metaChip(Icons.badge_outlined, 'Buckle $badge'),
                if (phone.isNotEmpty) _metaChip(Icons.phone_rounded, phone),
              ],
            ),
          ),
          const Spacer(),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              border: Border(top: BorderSide(color: _border)),
            ),
            child: pending
                ? Row(children: [
                    Expanded(
                      child: SizedBox(
                        height: 32,
                        child: OutlinedButton.icon(
                          onPressed: () => _openDetails(o),
                          icon: const Icon(Icons.visibility_outlined, size: 15),
                          label: Text('View',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600, fontSize: 12)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.navyMid,
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: _border),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 32,
                        child: FilledButton.icon(
                          onPressed: busy ? null : () => _approve(o),
                          icon: busy
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.check_rounded, size: 15),
                          label: Text('Approve',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600, fontSize: 12)),
                          style: FilledButton.styleFrom(
                            backgroundColor: _approveGreen,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor:
                                _approveGreen.withValues(alpha: 0.6),
                            disabledForegroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                    ),
                  ])
                : SizedBox(
                    height: 28,
                    child: Row(children: [
                      const SizedBox(width: 2),
                      Text(
                        'View details',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navyMid,
                        ),
                      ),
                      const Spacer(),
                      const Icon(Icons.chevron_right_rounded,
                          size: 18, color: AppColors.navyMid),
                    ]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statusPill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            text,
            style: GoogleFonts.poppins(
                fontSize: 10.5, fontWeight: FontWeight.w600, color: color),
          ),
        ]),
      );

  Widget _metaChip(IconData icon, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 12, color: AppColors.lightSubText),
          const SizedBox(width: 4),
          Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF334155),
            ),
          ),
        ]),
      );

  Widget _stateCard({required Widget child}) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: _border),
        ),
        child: child,
      );

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? action,
  }) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: _border),
        ),
        child: Column(children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.navyMid.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: AppColors.navyMid),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppColors.navyDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
                fontSize: 13, color: AppColors.lightSubText),
          ),
          if (action != null) ...[
            const SizedBox(height: 16),
            action,
          ],
        ]),
      );
}
