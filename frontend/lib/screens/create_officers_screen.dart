// lib/screens/create_officers_screen.dart
// Station Command Panel -> Create Officers: a Station Head creates officers
// for their own station and approves them on this same page, so these
// accounts never go to Pending Approvals. On a wide screen everything fits
// without scrolling: the form on the left, "Recently added" on the
// right.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// The ranks a Station Head may create: only those below the head's own rank,
/// shown as plain codes. A PI head gets API, PSI and the four base ranks; an
/// API head gets PSI and the four; anyone else gets ASI, HC, NPC and PC.
/// The first code of a pair is saved (same level).
List<String> stationOfficerRanks(String headDesignation) {
  const above = ['PI', 'API', 'PSI'];
  const base = ['ASI', 'HC', 'NPC', 'PC'];
  final i = above.indexOf(stationHeadRank(headDesignation));
  return i < 0 ? base : [...above.sublist(i + 1), ...base];
}

/// The head's rank as a plain code ("P.I." -> PI), or '' if there is none.
String stationHeadRank(String headDesignation) =>
    headDesignation.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');

/// Rank order for the Recently added list, highest first.
const officerRankOrder = [
  'PI',
  'API',
  'PSI',
  'ASI',
  'WASI',
  'HC',
  'WHC',
  'NPC',
  'WNPC',
  'PC',
  'WPC'
];

/// Officers grouped by rank (API down to PC; unknown ranks last), each group
/// keeping the order it came in.
List<MapEntry<String, List<Map<String, dynamic>>>> groupOfficersByRank(
    List<Map<String, dynamic>> officers) {
  final groups = <String, List<Map<String, dynamic>>>{};
  for (final o in officers) {
    final rank = stationHeadRank(o['designation']?.toString() ?? '');
    groups.putIfAbsent(rank.isEmpty ? 'Other' : rank, () => []).add(o);
  }
  int pos(String r) {
    final i = officerRankOrder.indexOf(r);
    return i < 0 ? officerRankOrder.length : i;
  }

  return groups.entries.toList()
    ..sort((a, b) => pos(a.key).compareTo(pos(b.key)));
}

/// The genders an officer can have.
const officerGenders = ['Male', 'Female', 'Transgender', 'Other'];

/// A random first password: letters, digits and one symbol.
String generateOfficerPassword([Random? random]) {
  final r = random ?? Random.secure();
  const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz';
  const digits = '23456789';
  String pick(String from, int n) =>
      List.generate(n, (_) => from[r.nextInt(from.length)]).join();
  return '${pick(letters, 1).toUpperCase()}${pick(letters, 5)}@${pick(digits, 3)}';
}

/// The designation saved for a rank picked from the list ("HC / WHC" -> HC).
String designationForRank(String rank) => rank.split('/').first.trim();

class CreateOfficersScreen extends StatefulWidget {
  const CreateOfficersScreen({super.key});

  @override
  State<CreateOfficersScreen> createState() => _CreateOfficersScreenState();
}

class _CreateOfficersScreenState extends State<CreateOfficersScreen> {
  static const _ink = AppColors.navyDark;
  static const _approveGreen = Color(0xFF2E7D32);

  final _api = ApiService();
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _buckleCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _personalEmailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController(text: 'Admin@123');
  String? _rank;
  String? _gender;
  bool _hidePassword = true;
  bool _submitting = false;
  String? _error;

  List<Map<String, dynamic>> _officers = [];
  bool _loadingOfficers = true;
  final Set<String> _approving = {};

  /// Emails of officers created on this visit: while there are any, the
  /// list is newest first with these tagged New; otherwise it is by rank.
  final Set<String> _addedThisVisit = {};

  @override
  void initState() {
    super.initState();
    _loadOfficers();
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _mobileCtrl,
      _buckleCtrl,
      _emailCtrl,
      _personalEmailCtrl,
      _passwordCtrl
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadOfficers() async {
    final res = await _api.get(ApiConfig.authStationCreatedOfficers);
    if (!mounted) return;
    setState(() {
      _loadingOfficers = false;
      if (res.isSuccess && res.data is List) {
        _officers = [
          for (final o in res.data as List)
            if (o is Map) Map<String, dynamic>.from(o)
        ];
      }
    });
  }

  void _clear() {
    _formKey.currentState?.reset();
    for (final c in [
      _nameCtrl,
      _mobileCtrl,
      _buckleCtrl,
      _emailCtrl,
      _personalEmailCtrl
    ]) {
      c.clear();
    }
    _passwordCtrl.text = 'Admin@123';
    setState(() {
      _rank = null;
      _gender = null;
      _error = null;
    });
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    setState(() {
      _submitting = true;
      _error = null;
    });
    final res = await _api.post(ApiConfig.authRegister, body: {
      'email': _emailCtrl.text.trim().toLowerCase(),
      'password': _passwordCtrl.text.trim(),
      'full_name': _nameCtrl.text.trim(),
      'phone': _mobileCtrl.text.replaceAll(RegExp(r'\D'), ''),
      'badge_number': _buckleCtrl.text.trim(),
      'designation': designationForRank(_rank!),
      'gender': _gender ?? '',
      'personal_email': _personalEmailCtrl.text.trim().toLowerCase(),
      'role_id': 'officer',
      'state_code': auth.stateCode.isNotEmpty ? auth.stateCode : 'MH',
      'district': auth.district,
      'division_name': auth.divisionName,
      'station_name': auth.stationName,
    });
    if (!mounted) return;
    if (res.isSuccess) {
      final name = _nameCtrl.text.trim();
      _addedThisVisit.add(_emailCtrl.text.trim().toLowerCase());
      _clear();
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$name was created. Approve it in Recently added.'),
        backgroundColor: _approveGreen,
      ));
      await _loadOfficers();
    } else {
      setState(() {
        _submitting = false;
        _error = res.errorMessage ?? 'Could not create the officer.';
      });
    }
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
    if (!res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(res.errorMessage ?? 'Could not approve.'),
        backgroundColor: AppColors.dangerRed,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final station =
        auth.stationName.isNotEmpty ? auth.stationName : 'Police Station';
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        title: Text(
          'Create Officers · $station',
          style: GoogleFonts.poppins(
              fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
        ),
        backgroundColor: AppColors.navyDark,
        elevation: 0,
        toolbarHeight: 48,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: LayoutBuilder(builder: (context, constraints) {
        final form = _formPane(station, auth.designation);
        // Wide: side by side; the officer list scrolls inside its own pane, so
        // a long list never runs past the bottom. Narrow (phone): one under
        // the other, and the page scrolls.
        final wide = constraints.maxWidth >= 760;
        final list = _officersPane(scrollable: wide);
        if (wide) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // A short window (or error lines under the boxes) makes the
                // form taller than the screen: then the form scrolls too.
                Expanded(
                  flex: 3,
                  child: SingleChildScrollView(
                    key: const ValueKey('create-officer-form-scroll'),
                    child: form,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: list),
              ],
            ),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(children: [form, const SizedBox(height: 12), list]),
        );
      }),
    );
  }

  BoxDecoration get _paneBox => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      );

  static const _line = Color(0xFFE2E8F0);
  static const _tint = Color(0xFFF8FAFC);
  static const _accentBg = Color(0xFFE8EAF6);

  Widget _formPane(String station, String headDesignation) {
    final ranks = stationOfficerRanks(headDesignation);
    final head = stationHeadRank(headDesignation);
    final headKnown = const ['PI', 'API', 'PSI'].contains(head);

    final left = [
      _field(
        'Full name',
        TextFormField(
          controller: _nameCtrl,
          decoration: _input('Ramesh K. Patil', Icons.person_outline_rounded),
          style: _text,
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Enter the full name' : null,
        ),
      ),
      _field(
        'Rank / designation',
        DropdownButtonFormField<String>(
          key: ValueKey('rank-${ranks.length}-$_rank'),
          initialValue: _rank,
          isExpanded: true,
          decoration: _input('Select rank', Icons.shield_outlined),
          style: _text,
          items: [
            // Why some ranks are missing: only those below the head show
            if (headKnown)
              DropdownMenuItem<String>(
                enabled: false,
                child: Text('Ranks below station head ($head)',
                    style: GoogleFonts.poppins(
                        fontSize: 11, color: AppColors.lightSubText)),
              ),
            for (final r in ranks) DropdownMenuItem(value: r, child: Text(r)),
          ],
          validator: (v) => v == null ? 'Select a rank' : null,
          onChanged: (v) => setState(() => _rank = v),
        ),
      ),
      _field(
        'Buckle no.',
        TextFormField(
          controller: _buckleCtrl,
          decoration: _input('MH-1244', Icons.badge_outlined),
          style: _text,
        ),
      ),
      _field(
        'Gender',
        DropdownButtonFormField<String>(
          key: ValueKey('gender-$_gender'),
          initialValue: _gender,
          isExpanded: true,
          decoration: _input('Select gender', Icons.wc_rounded),
          style: _text,
          items: [
            for (final g in officerGenders)
              DropdownMenuItem(value: g, child: Text(g)),
          ],
          onChanged: (v) => setState(() => _gender = v),
        ),
      ),
    ];

    final right = [
      _field(
        'Mobile number',
        TextFormField(
          controller: _mobileCtrl,
          keyboardType: TextInputType.phone,
          maxLength: 10,
          decoration: _input('98XXXXXXXX', Icons.phone_outlined)
              .copyWith(counterText: ''),
          style: _text,
          validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length == 10
              ? null
              : 'Enter 10 digits',
        ),
      ),
      _field(
        'Personal email',
        TextFormField(
          controller: _personalEmailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: _input('name@gmail.com', Icons.mail_outline_rounded),
          style: _text,
          validator: (v) {
            final t = (v ?? '').trim();
            return t.isEmpty || (t.contains('@') && t.contains('.'))
                ? null
                : 'Enter a valid email';
          },
        ),
      ),
      _field(
        'Government email / username',
        TextFormField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration:
              _input('officer@mahapolice.gov.in', Icons.alternate_email),
          style: _text,
          validator: (v) => (v ?? '').contains('@') && (v ?? '').contains('.')
              ? null
              : 'Enter a valid email',
        ),
      ),
      _field(
        'Initial password',
        TextFormField(
          controller: _passwordCtrl,
          obscureText: _hidePassword,
          decoration:
              _input('Initial password', Icons.lock_outline_rounded).copyWith(
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Generate a password',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  onPressed: () => setState(() {
                    _passwordCtrl.text = generateOfficerPassword();
                    _hidePassword = false;
                  }),
                ),
                IconButton(
                  tooltip: _hidePassword ? 'Show password' : 'Hide password',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                      _hidePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 18),
                  onPressed: () =>
                      setState(() => _hidePassword = !_hidePassword),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
          style: _text,
          validator: (v) => (v == null || v.trim().length < 6)
              ? 'At least 6 characters'
              : null,
        ),
      ),
    ];

    return Container(
      decoration: _paneBox,
      clipBehavior: Clip.antiAlias,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _formHeader(station, head),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.dangerRed.withValues(alpha: 0.08),
                    border: Border.all(
                        color: AppColors.dangerRed.withValues(alpha: 0.3)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(_error!,
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: AppColors.dangerRed)),
                ),
              ),
            LayoutBuilder(builder: (context, c) {
              // Narrow: the two sections one under the other
              if (c.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _section(1, 'Officer identity', left),
                    _section(2, 'Contact and login', right, tinted: true),
                  ],
                );
              }
              // Wide: side by side, built row by row so each pair of boxes
              // lines up even when one shows an error.
              return Stack(children: [
                Positioned.fill(
                  child: Row(children: [
                    const Expanded(child: SizedBox()),
                    Expanded(
                      child: Container(
                        decoration: const BoxDecoration(
                          color: _tint,
                          border: Border(left: BorderSide(color: _line)),
                        ),
                      ),
                    ),
                  ]),
                ),
                Column(children: [
                  _cells(_sectionTitle(1, 'Officer identity'),
                      _sectionTitle(2, 'Contact and login')),
                  for (var i = 0; i < left.length; i++)
                    _cells(left[i], right[i]),
                  const SizedBox(height: 6),
                ]),
              ]);
            }),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: _line))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _submitting ? null : _clear,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _ink,
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      minimumSize: const Size(0, 40),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    child:
                        Text('Clear', style: GoogleFonts.poppins(fontSize: 13)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _submitting ? null : _create,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.navyDark,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 40),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: _submitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check_circle_outline_rounded,
                            size: 18),
                    label: Text(
                      _submitting ? 'Creating...' : 'Create account',
                      style: GoogleFonts.poppins(
                          fontSize: 13, fontWeight: FontWeight.w600),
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

  /// Title on the left; the station and its head on the right
  Widget _formHeader(String station, String head) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _line))),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
                color: _accentBg, borderRadius: BorderRadius.circular(9)),
            child: const Icon(Icons.person_add_alt_1_outlined,
                size: 20, color: AppColors.navyMid),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Create officer account',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                    fontSize: 15, fontWeight: FontWeight.w600, color: _ink)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.apartment_outlined,
                          size: 13, color: AppColors.lightSubText),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(station,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                                fontSize: 11.5, color: AppColors.lightSubText)),
                      ),
                    ]),
                  ),
                  if (head.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text('Station head: $head',
                        style: GoogleFonts.poppins(
                            fontSize: 10.5, color: AppColors.lightSubText)),
                  ],
                ],
              ),
            ),
          ),
        ]),
      );

  /// A numbered section title: (1) Officer identity
  Widget _sectionTitle(int n, String text) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 10),
        child: Row(children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration:
                const BoxDecoration(color: _accentBg, shape: BoxShape.circle),
            child: Text('$n',
                style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navyMid)),
          ),
          const SizedBox(width: 8),
          Text(text,
              style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.lightSubText)),
        ]),
      );

  /// One section with its fields, for the narrow (stacked) layout
  Widget _section(int n, String title, List<Widget> fields,
          {bool tinted = false}) =>
      Container(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        decoration: tinted
            ? const BoxDecoration(
                color: _tint, border: Border(top: BorderSide(color: _line)))
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_sectionTitle(n, title), ...fields],
        ),
      );

  /// One row of the wide layout: a box from each section, side by side
  Widget _cells(Widget a, Widget b) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: a)),
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: b)),
        ],
      );

  TextStyle get _text => GoogleFonts.poppins(fontSize: 13, color: _ink);

  InputDecoration _input(String hint, [IconData? icon]) => InputDecoration(
        hintText: hint,
        hintStyle:
            GoogleFonts.poppins(fontSize: 13, color: AppColors.lightSubText),
        prefixIcon: icon == null
            ? null
            : Icon(icon, size: 18, color: AppColors.lightSubText),
        prefixIconConstraints:
            const BoxConstraints(minWidth: 38, minHeight: 40),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
      );

  /// A label on one line over its box
  Widget _field(String label, Widget box) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                    fontSize: 12, fontWeight: FontWeight.w600, color: _ink)),
            const SizedBox(height: 5),
            box,
          ],
        ),
      );

  Widget _officersPane({bool scrollable = false}) {
    final fresh = _addedThisVisit.isNotEmpty;
    final rows = <Widget>[];
    if (fresh) {
      // Just created one: newest first (the list comes newest first)
      for (final o in _officers) {
        rows.add(_officerRow(o, isNew: _isAddedThisVisit(o)));
      }
    } else {
      // Page opened again: grouped by rank, API down to PC
      for (final g in groupOfficersByRank(_officers)) {
        rows.add(_rankHeading(g.key, g.value.length));
        for (final o in g.value) {
          rows.add(_officerRow(o));
        }
      }
    }
    return Container(
      decoration: _paneBox,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: _line))),
            child: Row(children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                    color: _accentBg, borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.groups_outlined,
                    size: 18, color: AppColors.navyMid),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Recently added',
                    style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _ink)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('${_officers.length}',
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: AppColors.lightSubText)),
              ),
            ]),
          ),
          _listBody(
            scrollable: scrollable,
            children: [
              if (_loadingOfficers)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                      child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))),
                )
              else if (_officers.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('No officers added yet.',
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: AppColors.lightSubText)),
                )
              else
                ...rows,
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: Row(children: [
              const Icon(Icons.info_outline_rounded,
                  size: 14, color: AppColors.lightSubText),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                    'Approve here to activate. These never go to Pending Approvals.',
                    style: GoogleFonts.poppins(
                        fontSize: 10.5, color: AppColors.lightSubText)),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  /// The rows of Recently added; in the wide layout they scroll inside the
  /// pane (header and note stay put) instead of overflowing the screen.
  Widget _listBody({required bool scrollable, required List<Widget> children}) {
    const padding = EdgeInsets.fromLTRB(12, 8, 12, 2);
    if (!scrollable) {
      return Padding(
        padding: padding,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
    }
    return Flexible(
      child: ListView(
        key: const ValueKey('recently-added-list'),
        shrinkWrap: true,
        padding: padding,
        children: children,
      ),
    );
  }

  bool _isAddedThisVisit(Map<String, dynamic> o) => _addedThisVisit
      .contains((o['email']?.toString() ?? '').trim().toLowerCase());

  /// "PSI · 2" with a line to the right
  Widget _rankHeading(String rank, int count) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 6, left: 2),
        child: Row(children: [
          Text('$rank · $count',
              style: GoogleFonts.poppins(
                  fontSize: 11, color: AppColors.lightSubText)),
          const SizedBox(width: 8),
          const Expanded(child: Divider(height: 1, color: _line)),
        ]),
      );

  Widget _tag(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(5)),
        child: Text(text,
            style: GoogleFonts.poppins(
                fontSize: 10.5, fontWeight: FontWeight.w600, color: fg)),
      );

  Widget _officerRow(Map<String, dynamic> o, {bool isNew = false}) {
    final name = o['name']?.toString() ?? '';
    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    final rank = o['designation']?.toString() ?? '';
    final buckle = o['badge_number']?.toString() ?? '';
    final active = o['account_status'] == 'active';
    final uid = o['uid']?.toString() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _line),
      ),
      child: Row(children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: _accentBg,
          child: Text(initials,
              style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyMid)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Flexible(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _ink)),
                ),
                if (isNew) ...[
                  const SizedBox(width: 6),
                  _tag('New', const Color(0xFFFFF4D6), const Color(0xFF8A5A00)),
                ],
              ]),
              const SizedBox(height: 2),
              Row(children: [
                if (rank.isNotEmpty)
                  _tag(rank, const Color(0xFFF1F5F9), AppColors.lightSubText),
                if (rank.isNotEmpty && buckle.isNotEmpty)
                  const SizedBox(width: 6),
                if (buckle.isNotEmpty)
                  Flexible(
                    child: Text('Buckle $buckle',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                            fontSize: 11, color: AppColors.lightSubText)),
                  ),
              ]),
            ],
          ),
        ),
        if (active)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('Active',
                style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1B5E20))),
          )
        else if (o['account_status'] == 'inactive')
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('Deactivated',
                style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFB91C1C))),
          )
        else
          FilledButton.icon(
            onPressed: _approving.contains(uid) ? null : () => _approve(o),
            style: FilledButton.styleFrom(
              backgroundColor: _approveGreen,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
            ),
            icon: const Icon(Icons.check_rounded, size: 14),
            label: Text('Approve',
                style: GoogleFonts.poppins(
                    fontSize: 11.5, fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }
}
