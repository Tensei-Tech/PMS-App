// lib/screens/create_officers_screen.dart
// Station Command Panel -> Create Officers: a Station Head creates officers
// for their own station and approves them on this same page, so these
// accounts never go to Pending Approvals. On a wide screen everything fits
// without scrolling: the form on the left, "Officers you created" on the
// right.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// The ranks a Station Head may create, shown as pairs. A PI Station Head
/// also gets API and PSI. The first code of a pair is saved (same level).
List<String> stationOfficerRanks(String headDesignation) {
  const pairs = ['ASI / WASI', 'HC / WHC', 'NPC / WNPC', 'PC / WPC'];
  final key = headDesignation.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');
  return key == 'PI' ? ['API', 'PSI', ...pairs] : pairs;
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
  final _passwordCtrl = TextEditingController(text: 'Admin@123');
  String? _rank;
  bool _hidePassword = true;
  bool _submitting = false;
  String? _error;

  List<Map<String, dynamic>> _officers = [];
  bool _loadingOfficers = true;
  final Set<String> _approving = {};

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
    for (final c in [_nameCtrl, _mobileCtrl, _buckleCtrl, _emailCtrl]) {
      c.clear();
    }
    _passwordCtrl.text = 'Admin@123';
    setState(() {
      _rank = null;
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
      'role_id': 'officer',
      'state_code': auth.stateCode.isNotEmpty ? auth.stateCode : 'MH',
      'district': auth.district,
      'division_name': auth.divisionName,
      'station_name': auth.stationName,
    });
    if (!mounted) return;
    if (res.isSuccess) {
      final name = _nameCtrl.text.trim();
      _clear();
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$name was created. Approve it in Officers you created.'),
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
        final list = _officersPane();
        // Wide: side by side, no scrolling. Narrow (phone): one under the other.
        if (constraints.maxWidth >= 760) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: form),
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

  Widget _paneTitle(IconData icon, String text, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(children: [
          Icon(icon, size: 16, color: AppColors.navyMid),
          const SizedBox(width: 6),
          Text(text,
              style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyMid)),
          const Spacer(),
          if (trailing != null) trailing,
        ]),
      );

  Widget _formPane(String station, String headDesignation) {
    final ranks = stationOfficerRanks(headDesignation);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _paneBox,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _paneTitle(Icons.badge_outlined, 'New officer'),
            if (_error != null) ...[
              Container(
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
              const SizedBox(height: 10),
            ],
            // Two equal boxes per row; the email takes the full width
            _pair(
              _field('Police Station', _locked(station)),
              _field(
                'Rank / Designation',
                DropdownButtonFormField<String>(
                  key: ValueKey('rank-${ranks.length}-$_rank'),
                  initialValue: _rank,
                  isExpanded: true,
                  decoration: _input('Select rank'),
                  style: GoogleFonts.poppins(fontSize: 13, color: _ink),
                  items: [
                    for (final r in ranks)
                      DropdownMenuItem(value: r, child: Text(r)),
                  ],
                  validator: (v) => v == null ? 'Select a rank' : null,
                  onChanged: (v) => setState(() => _rank = v),
                ),
              ),
            ),
            _pair(
              _field(
                'Officer Full Name',
                TextFormField(
                  controller: _nameCtrl,
                  decoration: _input('e.g. Ramesh K. Patil'),
                  style: _text,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter the full name'
                      : null,
                ),
              ),
              _field(
                'Mobile Number',
                TextFormField(
                  controller: _mobileCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  decoration:
                      _input('10-digit number').copyWith(counterText: ''),
                  style: _text,
                  validator: (v) =>
                      (v ?? '').replaceAll(RegExp(r'\D'), '').length == 10
                          ? null
                          : 'Enter 10 digits',
                ),
              ),
            ),
            _pair(
              _field(
                'Buckle No.',
                TextFormField(
                  controller: _buckleCtrl,
                  decoration: _input('e.g. MH-1244'),
                  style: _text,
                ),
              ),
              _field(
                'Initial Password',
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _hidePassword,
                  decoration: _input('Initial password').copyWith(
                    suffixIcon: IconButton(
                      icon: Icon(
                          _hidePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18),
                      onPressed: () =>
                          setState(() => _hidePassword = !_hidePassword),
                    ),
                  ),
                  style: _text,
                  validator: (v) => (v == null || v.trim().length < 6)
                      ? 'At least 6 characters'
                      : null,
                ),
              ),
            ),
            _field(
              'Government Email Address',
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: _input('officer@mahapolice.gov.in'),
                style: _text,
                validator: (v) =>
                    (v ?? '').contains('@') && (v ?? '').contains('.')
                        ? null
                        : 'Enter a valid email',
              ),
            ),
            const SizedBox(height: 4),
            const Divider(height: 20, color: Color(0xFFEEF2F7)),
            Row(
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
                      : const Icon(Icons.check_circle_rounded, size: 18),
                  label: Text(
                    _submitting ? 'Creating...' : 'Create Officer Account',
                    style: GoogleFonts.poppins(
                        fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  TextStyle get _text => GoogleFonts.poppins(fontSize: 13, color: _ink);

  InputDecoration _input(String hint) => InputDecoration(
        hintText: hint,
        hintStyle:
            GoogleFonts.poppins(fontSize: 13, color: AppColors.lightSubText),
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

  Widget _locked(String station) => InputDecorator(
        decoration: _input('').copyWith(fillColor: const Color(0xFFF1F5F9)),
        child: Row(children: [
          const Icon(Icons.lock_outline_rounded,
              size: 14, color: AppColors.lightSubText),
          const SizedBox(width: 6),
          Expanded(
            child: Text(station,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: _text),
          ),
        ]),
      );

  /// A label on one line over its box
  Widget _field(String label, Widget box) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                    fontSize: 12, fontWeight: FontWeight.w600, color: _ink)),
            const SizedBox(height: 4),
            box,
          ],
        ),
      );

  Widget _pair(Widget a, Widget b) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 12),
          Expanded(child: b),
        ],
      );

  Widget _officersPane() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _paneBox,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _paneTitle(
            Icons.groups_outlined,
            'Officers you created',
            trailing: Text('${_officers.length}',
                style: GoogleFonts.poppins(
                    fontSize: 11, color: AppColors.lightSubText)),
          ),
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
              child: Text('No officers created yet.',
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: AppColors.lightSubText)),
            )
          else
            for (final o in _officers) _officerRow(o),
          const SizedBox(height: 4),
          Text('Approve here to activate. These never go to Pending Approvals.',
              style: GoogleFonts.poppins(
                  fontSize: 10.5, color: AppColors.lightSubText)),
        ],
      ),
    );
  }

  Widget _officerRow(Map<String, dynamic> o) {
    final name = o['name']?.toString() ?? '';
    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    final sub = [o['designation'], o['badge_number']]
        .map((v) => v?.toString() ?? '')
        .where((v) => v.isNotEmpty)
        .join(' · ');
    final active = o['account_status'] == 'active';
    final uid = o['uid']?.toString() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: const Color(0xFFE8EAF6),
          child: Text(initials,
              style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyMid)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _ink)),
              if (sub.isNotEmpty)
                Text(sub,
                    style: GoogleFonts.poppins(
                        fontSize: 10.5, color: AppColors.lightSubText)),
            ],
          ),
        ),
        if (active)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('Active',
                style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1B5E20))),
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
