// lib/screens/my_station_screen.dart
// My Station: what every station officer and staff member sees from the
// menu's admin entry. Their own station only (no station to pick): a navy
// header with the station head and the counts, a search and rank filter,
// and two plain columns side by side, officers (PI to PSI) and staff
// (ASI to PC). Little color: only the header and the head's gold crown.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class MyStationScreen extends StatefulWidget {
  const MyStationScreen({super.key});

  /// Officer ranks, highest first; every other rank is staff.
  static const officerRanks = ['PI', 'API', 'PSI'];

  /// Staff ranks, highest first; unknown ranks go last.
  static const staffRanks = ['ASI', 'HC', 'PN', 'NPC', 'PC'];

  /// The rank tabs, in order.
  static const filterRanks = ['PI', 'API', 'PSI', 'ASI', 'HC', 'NPC', 'PC'];

  static String rankOf(Map<String, dynamic> p) =>
      (p['designation'] ?? '').toString().trim().toUpperCase();

  static String nameOf(Map<String, dynamic> p) =>
      (p['name'] ?? '').toString().trim();

  static bool isOfficer(Map<String, dynamic> p) =>
      officerRanks.contains(rankOf(p));

  static int _rankOrder(Map<String, dynamic> p) {
    final ranks = [...officerRanks, ...staffRanks];
    final i = ranks.indexOf(rankOf(p));
    return i < 0 ? ranks.length : i;
  }

  /// The one station head shown: of everyone with a station head role, the
  /// highest rank (a station can hold more than one such account).
  static Map<String, dynamic>? headOf(Iterable<Map<String, dynamic>> people) {
    final heads = people.where((p) => p['is_station_head'] == true).toList()
      ..sort((a, b) => _rankOrder(a).compareTo(_rankOrder(b)));
    return heads.isEmpty ? null : heads.first;
  }

  /// [head] first, then by rank, then by name.
  static List<Map<String, dynamic>> sorted(
      Iterable<Map<String, dynamic>> people, Map<String, dynamic>? head) {
    int order(Map<String, dynamic> p) =>
        identical(p, head) ? -1 : _rankOrder(p);
    return people.toList()
      ..sort((a, b) {
        final byRank = order(a).compareTo(order(b));
        if (byRank != 0) return byRank;
        return nameOf(a).toLowerCase().compareTo(nameOf(b).toLowerCase());
      });
  }

  static String initials(String name) => name
      .replaceAll('.', ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .take(2)
      .map((w) => w[0].toUpperCase())
      .join();

  @override
  State<MyStationScreen> createState() => _MyStationScreenState();
}

class _MyStationScreenState extends State<MyStationScreen> {
  static const _navy = AppColors.navyMid;
  static const _navyText = Color(0xFFC5CAE9);
  static const _gold = AppColors.goldLight;
  static const _ink = AppColors.navyDark;
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);
  static const _rowLine = Color(0xFFEEF1F5);
  // Avatars: everyone navy, the head gold
  static const _avatar = AppColors.navyMid;
  static const _headAvatar = AppColors.goldPrimary;
  static const _rankBorder = Color(0xFFCBD5E1);

  final _api = ApiService();
  final _search = TextEditingController();
  List<Map<String, dynamic>> _people = [];
  String _station = '';
  String _rank = '';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await _api.get(ApiConfig.authMyStationStaff);
    if (!mounted) return;
    setState(() {
      _loading = false;
      final data = res.data;
      if (res.isSuccess && data is Map) {
        _station = (data['station_name'] ?? '').toString();
        _people = [
          for (final p in (data['people'] as List? ?? const []))
            if (p is Map) Map<String, dynamic>.from(p)
        ];
      } else {
        _error = res.errorMessage ?? 'Could not load your station.';
      }
    });
  }

  TextStyle _font(double size,
          {FontWeight weight = FontWeight.w400, Color color = _ink}) =>
      GoogleFonts.poppins(fontSize: size, fontWeight: weight, color: color);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final station = _station.isNotEmpty ? _station : auth.stationName;
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: _ink, size: 19),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Text('My station', style: _font(17, weight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: _ink),
            onPressed: _loading ? null : _load,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildError()
              : _buildBody(station),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error!,
              textAlign: TextAlign.center, style: _font(13, color: _muted)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _load, child: const Text('Try again')),
        ],
      ),
    );
  }

  Widget _buildBody(String station) {
    final head = MyStationScreen.headOf(_people);
    final officers = _people.where(MyStationScreen.isOfficer).toList();
    final staff = _people.where((p) => !MyStationScreen.isOfficer(p)).toList();

    final query = _search.text.trim().toLowerCase();
    bool matches(Map<String, dynamic> p) =>
        (_rank.isEmpty || MyStationScreen.rankOf(p) == _rank) &&
        MyStationScreen.nameOf(p).toLowerCase().contains(query);
    final shownOfficers = MyStationScreen.sorted(officers.where(matches), head);
    final shownStaff = MyStationScreen.sorted(staff.where(matches), head);
    final filtering = query.isNotEmpty || _rank.isNotEmpty;

    final contentWidth =
        (MediaQuery.of(context).size.width - 32).clamp(0.0, 1100.0);
    final filterExtent = contentWidth < 760 ? 122.0 : 68.0;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child:
                    _buildHeader(station, head, officers.length, staff.length),
              ),
            ),
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _PinnedFilterDelegate(
            extent: filterExtent,
            child: _buildFilters(),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: filtering && shownOfficers.isEmpty && shownStaff.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Text('No one matches that search.',
                            textAlign: TextAlign.center,
                            style: _font(13, color: _muted)),
                      )
                    : LayoutBuilder(builder: (context, constraints) {
                        final officerCol = _buildColumn('Officers', 'PI to PSI',
                            shownOfficers, head, 'No officers yet.');
                        final staffCol = _buildColumn('Staff', 'ASI to PC',
                            shownStaff, head, 'No staff yet.');
                        if (constraints.maxWidth < 720) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              officerCol,
                              const SizedBox(height: 12),
                              staffCol
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: officerCol),
                            const SizedBox(width: 12),
                            Expanded(child: staffCol),
                          ],
                        );
                      }),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(
      String station, Map<String, dynamic>? head, int officers, int staff) {
    return LayoutBuilder(builder: (context, constraints) {
      // Phones: a shorter card, smaller type, counts on one line.
      final compact = constraints.maxWidth < 520;
      final title = Row(
        children: [
          Container(
            width: compact ? 36 : 44,
            height: compact ? 36 : 44,
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(compact ? 9 : 10)),
            child: Icon(Icons.shield_outlined,
                color: _gold, size: compact ? 19 : 23),
          ),
          SizedBox(width: compact ? 10 : 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(station.isNotEmpty ? station : 'Your station',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _font(compact ? 15 : 17,
                        weight: FontWeight.w600, color: Colors.white)),
                Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'Station head: '),
                    TextSpan(
                        text: head == null
                            ? 'Not set yet'
                            : MyStationScreen.nameOf(head),
                        style: _font(compact ? 11.5 : 12,
                            weight: FontWeight.w500,
                            color: head == null ? _navyText : _gold)),
                  ]),
                  key: const ValueKey('my-station-head'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _font(compact ? 11.5 : 12, color: _navyText),
                ),
              ],
            ),
          ),
        ],
      );
      final counts = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _count('Total', officers + staff, _gold,
              first: true, compact: compact),
          _count('Officers', officers, Colors.white, compact: compact),
          _count('Staff', staff, Colors.white, compact: compact),
        ],
      );
      return Container(
        padding: compact
            ? const EdgeInsets.fromLTRB(14, 12, 14, 12)
            : const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
            color: _navy, borderRadius: BorderRadius.circular(12)),
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.only(top: 10),
                    decoration: BoxDecoration(
                      border: Border(
                          top: BorderSide(
                              color: Colors.white.withValues(alpha: 0.12))),
                    ),
                    // Shrinks rather than overflow on very narrow phones.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: counts,
                    ),
                  ),
                ],
              )
            : Row(children: [Expanded(child: title), counts]),
      );
    });
  }

  Widget _count(String label, int value, Color color,
      {bool first = false, bool compact = false}) {
    final divider = first
        ? null
        : Border(left: BorderSide(color: Colors.white.withValues(alpha: 0.15)));
    if (compact) {
      // "17 Total" on one line
      return Container(
        padding: EdgeInsets.only(left: first ? 0 : 12, right: 12),
        decoration: BoxDecoration(border: divider),
        child: Row(
          key: ValueKey('my-station-count-$label'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text('$value',
                style: _font(15, weight: FontWeight.w600, color: color)),
            const SizedBox(width: 5),
            Text(label, style: _font(11, color: _navyText)),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(border: divider),
      child: Column(
        key: ValueKey('my-station-count-$label'),
        children: [
          Text('$value',
              style: _font(18, weight: FontWeight.w600, color: color)),
          Text(label, style: _font(11, color: _navyText)),
        ],
      ),
    );
  }

  /// Rank tabs and search in one white bar, styled like the app's case
  /// status tabs (FormIVStatusTabBar): underline on the selected tab and a
  /// count badge beside each label.
  Widget _buildFilters() {
    const accent = Color(0xFF1976D2);
    int countOf(String rank) => rank.isEmpty
        ? _people.length
        : _people.where((p) => MyStationScreen.rankOf(p) == rank).length;

    Widget tab(String label, String rank) {
      final on = _rank == rank;
      return InkWell(
        key: ValueKey('my-station-rank-${rank.isEmpty ? 'All' : rank}'),
        onTap: () => setState(() => _rank = rank),
        hoverColor: Colors.transparent,
        splashColor: _navy.withValues(alpha: 0.08),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                  color: on ? accent : Colors.transparent, width: 2.5),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: _font(13,
                      weight: on ? FontWeight.w700 : FontWeight.w500,
                      color: on ? _ink : AppColors.lightSubText)),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: on ? const Color(0xFFE8F1FC) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Text('${countOf(rank)}',
                    style: _font(10.5,
                        weight: FontWeight.w700, color: on ? accent : _muted)),
              ),
            ],
          ),
        ),
      );
    }

    final tabs = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          tab('All', ''),
          for (final r in MyStationScreen.filterRanks) tab(r, r),
        ],
      ),
    );

    final border = OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _border));
    final search = SizedBox(
      height: 38,
      child: TextField(
        controller: _search,
        onChanged: (_) => setState(() {}),
        style: _font(13),
        decoration: InputDecoration(
          hintText: 'Search by name',
          hintStyle: _font(13, color: _muted),
          prefixIcon: const Icon(Icons.search_rounded, size: 19, color: _muted),
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          contentPadding: EdgeInsets.zero,
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(
              borderSide: const BorderSide(color: _navy, width: 1.2)),
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: search),
              tabs,
            ],
          );
        }
        return Row(
          children: [
            const SizedBox(width: 4),
            Expanded(child: tabs),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(width: 260, child: search),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildColumn(
      String title,
      String ranks,
      List<Map<String, dynamic>> people,
      Map<String, dynamic>? head,
      String empty) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Text(title, style: _font(14, weight: FontWeight.w600)),
                const SizedBox(width: 8),
                Text(ranks, style: _font(12, color: _muted)),
                const Spacer(),
                Text('${people.length}',
                    style: _font(12, weight: FontWeight.w500)),
              ],
            ),
          ),
          if (people.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: _rowLine))),
              child: Text(empty, style: _font(12.5, color: _muted)),
            ),
          for (final p in people) _buildRow(p, identical(p, head)),
        ],
      ),
    );
  }

  Widget _buildRow(Map<String, dynamic> p, bool isHead) {
    final name = MyStationScreen.nameOf(p);
    final rank = MyStationScreen.rankOf(p);
    final role = MyStationScreen.isOfficer(p) ? 'Officer' : 'Staff';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration:
          const BoxDecoration(border: Border(top: BorderSide(color: _rowLine))),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: isHead ? _headAvatar : _avatar,
            child: Text(MyStationScreen.initials(name),
                style: _font(12,
                    weight: FontWeight.w600,
                    color: isHead ? _ink : Colors.white)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _font(13, weight: FontWeight.w500)),
                Row(
                  children: [
                    if (isHead) ...[
                      const Icon(Icons.workspace_premium_rounded,
                          size: 13, color: AppColors.goldPrimary),
                      const SizedBox(width: 3),
                    ],
                    Text(isHead ? 'Station head' : role,
                        style: _font(11, color: _muted)),
                  ],
                ),
              ],
            ),
          ),
          if (rank.isNotEmpty) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                  border: Border.all(color: _rankBorder),
                  borderRadius: BorderRadius.circular(10)),
              child: Text(rank,
                  style: _font(11, weight: FontWeight.w500, color: _navy)),
            ),
          ],
        ],
      ),
    );
  }
}

class _PinnedFilterDelegate extends SliverPersistentHeaderDelegate {
  final double extent;
  final Widget child;

  const _PinnedFilterDelegate({
    required this.extent,
    required this.child,
  });

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: const Color(0xFFF8FAFC),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: child,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _PinnedFilterDelegate oldDelegate) => true;
}
