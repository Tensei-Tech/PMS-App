// lib/widgets/officer_details_dialog.dart
// Officer Details: one compact screen with the officer in the header, Contact
// and role next to Jurisdiction, and the documents as small tiles. Opened for
// a registration review it has Approve / Reject. Opened by the officer's own
// Station Head (manageable) it has Edit (mobile, personal email, role, rank
// only), Transfer, Change password and Deactivate / Activate; each opens in
// the dialog itself.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/create_officers_screen.dart'
    show generateOfficerPassword, stationOfficerRanks;
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../services/case_service.dart';
import '../theme/app_theme.dart';

/// The roles a Station Head can give an officer (only those below their own).
const stationOfficerRoles = {'officer': 'Officer'};

enum _Mode { view, edit, password, transfer, deactivate }

class OfficerDetailsDialog extends StatefulWidget {
  final Map<String, dynamic> officerData;
  final Function(String uid, String name)? onApprove;
  final Function(String uid, String name)? onReject;
  final bool isBusy;

  /// The officer's own Station Head opened it: show the action buttons.
  final bool manageable;

  /// The Station Head's rank, for the ranks Edit offers.
  final String headDesignation;

  /// Called with the officer's new details after any change.
  final ValueChanged<Map<String, dynamic>>? onChanged;

  const OfficerDetailsDialog({
    super.key,
    required this.officerData,
    this.onApprove,
    this.onReject,
    this.isBusy = false,
    this.manageable = false,
    this.headDesignation = '',
    this.onChanged,
  });

  static void show(
    BuildContext context, {
    required Map<String, dynamic> officerData,
    Function(String uid, String name)? onApprove,
    Function(String uid, String name)? onReject,
    bool isBusy = false,
    bool manageable = false,
    String headDesignation = '',
    ValueChanged<Map<String, dynamic>>? onChanged,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => OfficerDetailsDialog(
        officerData: officerData,
        onApprove: onApprove,
        onReject: onReject,
        isBusy: isBusy,
        manageable: manageable,
        headDesignation: headDesignation,
        onChanged: onChanged,
      ),
    );
  }

  @override
  State<OfficerDetailsDialog> createState() => _OfficerDetailsDialogState();
}

class _OfficerDetailsDialogState extends State<OfficerDetailsDialog> {
  static const _ink = AppColors.navyDark;
  static const _sub = Color(0xFF64748B);
  static const _muted = Color(0xFF94A3B8);
  static const _line = Color(0xFFE2E8F0);
  static const _accentBg = Color(0xFFEEF2FF);
  static const _green = Color(0xFF15803D);
  static const _red = Color(0xFFDC2626);

  final _api = ApiService();
  late final Map<String, dynamic> _o = Map.of(widget.officerData);
  _Mode _mode = _Mode.view;
  bool _saving = false;
  String? _error;
  String? _notice;

  final _mobileCtrl = TextEditingController();
  final _personalEmailCtrl = TextEditingController();
  final _pw1Ctrl = TextEditingController();
  final _pw2Ctrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  String? _role;
  String? _rank;
  String? _toStation;
  bool _showPassword = false;
  List<String> _stations = [];
  bool _loadingStations = false;

  @override
  void dispose() {
    for (final c in [
      _mobileCtrl,
      _personalEmailCtrl,
      _pw1Ctrl,
      _pw2Ctrl,
      _reasonCtrl
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String _s(String key) => _o[key]?.toString() ?? '';
  String get _uid =>
      _o['registration_uid']?.toString() ?? _o['uid']?.toString() ?? '';
  String get _name => _o['name']?.toString() ?? _o['title']?.toString() ?? '';
  String get _status => _o['account_status']?.toString() ?? 'pending_approval';
  bool get _isActive => _status == 'active';
  bool get _isInactive => _status == 'inactive';
  bool get _isReview => widget.onApprove != null || widget.onReject != null;

  /// Actions only for the Station Head, and only on an account in use
  /// (a pending sign-up is approved, not managed).
  bool get _canManage =>
      widget.manageable && !_isReview && (_isActive || _isInactive);

  String get _station => _o['target_station']?.toString() ?? _s('station_name');
  String get _district => _o['target_district']?.toString() ?? _s('district');

  // ── Actions ──

  void _open(_Mode mode) {
    setState(() {
      _mode = mode;
      _error = null;
      _notice = null;
      if (mode == _Mode.edit) {
        _mobileCtrl.text = _s('phone');
        _personalEmailCtrl.text = _s('personal_email');
        final role = _s('role_id');
        _role = stationOfficerRoles.containsKey(role) ? role : 'officer';
        _rank = _s('designation').isEmpty ? null : _s('designation');
      } else if (mode == _Mode.password) {
        _pw1Ctrl.clear();
        _pw2Ctrl.clear();
        _showPassword = false;
      } else if (mode == _Mode.transfer) {
        _toStation = null;
        _reasonCtrl.clear();
        _loadStations();
      }
    });
  }

  Future<void> _loadStations() async {
    if (_stations.isNotEmpty || _loadingStations) return;
    setState(() => _loadingStations = true);
    final rows = await CaseService()
        .fetchStations(districtId: _district.isEmpty ? null : _district);
    if (!mounted) return;
    final here = _station.trim().toLowerCase();
    setState(() {
      _loadingStations = false;
      _stations = rows
          .map((s) => (s['station_name'] ?? s['name'] ?? '').toString().trim())
          .where((n) => n.isNotEmpty && n.toLowerCase() != here)
          .toSet()
          .toList()
        ..sort();
    });
  }

  void _changed(String notice) {
    widget.onChanged?.call(Map.of(_o));
    setState(() {
      _saving = false;
      _mode = _Mode.view;
      _error = null;
      _notice = notice;
    });
  }

  void _failed(ApiResponse res, String fallback) {
    setState(() {
      _saving = false;
      _error = res.errorMessage ?? fallback;
    });
  }

  Future<void> _confirm() async {
    switch (_mode) {
      case _Mode.edit:
        return _saveEdit();
      case _Mode.password:
        return _savePassword();
      case _Mode.transfer:
        return _sendTransfer();
      case _Mode.deactivate:
        return _setStatus('deactivate');
      case _Mode.view:
        return;
    }
  }

  Future<void> _saveEdit() async {
    final phone = _mobileCtrl.text.replaceAll(RegExp(r'\D'), '');
    final email = _personalEmailCtrl.text.trim().toLowerCase();
    if (phone.length != 10) {
      return setState(() => _error = 'Enter a 10-digit mobile number.');
    }
    if (email.isNotEmpty && !(email.contains('@') && email.contains('.'))) {
      return setState(() => _error = 'Enter a valid personal email.');
    }
    if (_rank == null) return setState(() => _error = 'Select a rank.');
    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await _api.patch(ApiConfig.authStationOfficer(_uid), body: {
      'phone': phone,
      'personal_email': email,
      'role_id': _role ?? 'officer',
      'designation': designationForRankCode(_rank!),
    });
    if (!mounted) return;
    if (!res.isSuccess) return _failed(res, 'Could not save the changes.');
    final data = res.data is Map ? Map<String, dynamic>.from(res.data) : {};
    _o
      ..['phone'] = data['phone'] ?? phone
      ..['personal_email'] = data['personal_email'] ?? email
      ..['role_id'] = data['role_id'] ?? _role
      ..['designation'] = data['designation'] ?? _rank;
    _changed('Changes saved.');
  }

  Future<void> _savePassword() async {
    final pw = _pw1Ctrl.text.trim();
    if (pw.length < 6) {
      return setState(
          () => _error = 'The password needs at least 6 characters.');
    }
    if (pw != _pw2Ctrl.text.trim()) {
      return setState(() => _error = "The passwords don't match.");
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await _api.post(ApiConfig.authStationOfficerPassword(_uid),
        body: {'password': pw});
    if (!mounted) return;
    if (!res.isSuccess) return _failed(res, 'Could not update the password.');
    _changed('Password updated. Share it with the officer in person.');
  }

  Future<void> _sendTransfer() async {
    if (_toStation == null) {
      return setState(() => _error = 'Select a police station.');
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await _api.post(ApiConfig.authStationOfficerTransfer(_uid),
        body: {
          'to_station_name': _toStation,
          'reason': _reasonCtrl.text.trim()
        });
    if (!mounted) return;
    if (!res.isSuccess) return _failed(res, 'Could not send the transfer.');
    _changed(
        'Transfer request sent to $_toStation. The officer stays here until it is approved.');
  }

  Future<void> _setStatus(String action) async {
    setState(() {
      _saving = true;
      _error = null;
      _notice = null;
    });
    final res = await _api.post(ApiConfig.authStationOfficerStatus(_uid),
        body: {'action': action});
    if (!mounted) return;
    if (!res.isSuccess) {
      return _failed(res, 'Could not $action the account.');
    }
    _o['account_status'] = action == 'deactivate' ? 'inactive' : 'active';
    _changed(action == 'deactivate'
        ? 'Account deactivated. ${_name.isEmpty ? 'The officer' : _name} can\'t sign in.'
        : 'Account activated. ${_name.isEmpty ? 'The officer' : _name} can sign in again.');
  }

  // ── Build ──

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxWidth: 680, maxHeight: size.height * 0.92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            if (_isInactive)
              _banner(
                  Icons.lock_outline_rounded,
                  'This officer can\'t sign in until you activate the account.',
                  const Color(0xFFFEF2F2),
                  _red),
            if (_notice != null)
              _banner(Icons.check_circle_outline_rounded, _notice!,
                  const Color(0xFFECFDF5), _green),
            if (_error != null)
              _banner(Icons.error_outline_rounded, _error!,
                  const Color(0xFFFEF2F2), _red),
            // Scrolls only when the screen is too small for it all
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(builder: (context, c) {
                      final contact = _section(
                          Icons.contact_page_outlined,
                          _mode == _Mode.edit
                              ? 'CONTACT AND ROLE · EDITING'
                              : 'CONTACT AND ROLE',
                          _mode == _Mode.edit ? _editBox() : _contactBox(),
                          highlight: _mode == _Mode.edit);
                      final place = _section(Icons.place_outlined,
                          'JURISDICTION', _jurisdictionBox());
                      if (c.maxWidth < 520) {
                        return Column(children: [
                          contact,
                          const SizedBox(height: 12),
                          place
                        ]);
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: contact),
                          const SizedBox(width: 14),
                          Expanded(child: place),
                        ],
                      );
                    }),
                    if (_mode == _Mode.password) _passwordPanel(),
                    if (_mode == _Mode.transfer) _transferPanel(),
                    if (_mode == _Mode.deactivate) _deactivatePanel(),
                    if (_mode == _Mode.view) ...[
                      const SizedBox(height: 14),
                      _documents(),
                    ],
                  ],
                ),
              ),
            ),
            if (_isReview) _reviewFooter(),
            if (_canManage) _manageFooter(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final rank = _s('designation');
    final photoUrl = _s('photo_url');
    final where = [_station, _district].where((v) => v.isNotEmpty).join(' · ');
    final initials = _name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration:
          const BoxDecoration(border: Border(bottom: BorderSide(color: _line))),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: _accentBg, borderRadius: BorderRadius.circular(12)),
          clipBehavior: Clip.antiAlias,
          child: photoUrl.isNotEmpty
              ? Image.network(photoUrl,
                  fit: BoxFit.cover,
                  width: 46,
                  height: 46,
                  errorBuilder: (_, __, ___) => _initials(initials))
              : _initials(initials),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                      _name.isNotEmpty ? _name : 'Officer registration request',
                      style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _ink)),
                  if (rank.isNotEmpty)
                    _tag(rank, const Color(0xFFF1F5F9), _sub),
                  _statusPill(),
                ],
              ),
              if (where.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(children: [
                    const Icon(Icons.apartment_outlined, size: 13, color: _sub),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(where,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              GoogleFonts.poppins(fontSize: 12, color: _sub)),
                    ),
                  ]),
                ),
            ],
          ),
        ),
        Material(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => Navigator.pop(context),
            child: const SizedBox(
              width: 32,
              height: 32,
              child: Icon(Icons.close_rounded, color: _sub, size: 18),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _initials(String text) => Text(text.isEmpty ? '?' : text,
      style: GoogleFonts.poppins(
          fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.navyMid));

  Widget _statusPill() {
    final pending = _status.startsWith('pending');
    final (label, fg, bg) = _isActive
        ? ('Active', _green, const Color(0xFFECFDF5))
        : _isInactive
            ? ('Deactivated', _red, const Color(0xFFFEF2F2))
            : pending
                ? ('Pending approval', AppColors.navyMid, _accentBg)
                : (_status.replaceAll('_', ' '), _red, const Color(0xFFFEF2F2));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(label,
          style: GoogleFonts.poppins(
              fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
    );
  }

  Widget _tag(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(5)),
        child: Text(text,
            style: GoogleFonts.poppins(
                fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
      );

  Widget _banner(IconData icon, String text, Color bg, Color fg) => Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
        child: Row(children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child:
                Text(text, style: GoogleFonts.poppins(fontSize: 12, color: fg)),
          ),
        ]),
      );

  Widget _section(IconData icon, String title, Widget box,
          {bool highlight = false}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(icon, size: 14, color: _sub),
            const SizedBox(width: 6),
            Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                    color: highlight ? AppColors.navyMid : _sub)),
          ]),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: highlight
                      ? AppColors.navyMid.withValues(alpha: 0.4)
                      : _line),
            ),
            child: box,
          ),
        ],
      );

  /// Label above value, "Not submitted" when empty
  Widget _cell(String label, String value,
      {IconData? icon, bool first = false, Widget? child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
          border: first ? null : const Border(top: BorderSide(color: _line))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: _muted),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(fontSize: 10.5, color: _muted)),
            ),
          ]),
          const SizedBox(height: 2),
          child ??
              Text(value.trim().isEmpty ? 'Not submitted' : value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: value.trim().isEmpty
                      ? GoogleFonts.poppins(fontSize: 12.5, color: _muted)
                      : GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _ink)),
        ],
      ),
    );
  }

  Widget _contactBox() {
    const roleLabels = {
      'master_admin': 'Master Admin',
      'state_admin': 'State Admin',
      'state_super_admin': 'State Admin',
      'district_admin': 'District Admin',
      'city_admin': 'City Admin',
      'division_admin': 'Division Admin',
      'station_head': 'Station Head',
      'station_admin': 'Station Head',
      'officer': 'Officer',
    };
    final roleId = _s('role_id');
    final badge = _o['badge_number']?.toString() ?? _s('govt_id');
    return Column(children: [
      _cell('Government email', _s('email'),
          icon: Icons.alternate_email, first: true),
      _cell('Mobile number', _s('phone'), icon: Icons.phone_outlined),
      _cell('Personal email', _s('personal_email'),
          icon: Icons.mail_outline_rounded),
      Row(children: [
        Expanded(
            child: _cell(
                'Role', roleLabels[roleId] ?? roleId.replaceAll('_', ' '),
                icon: Icons.admin_panel_settings_outlined)),
        Expanded(
            child: _cell('Badge no. / govt ID', badge,
                icon: Icons.badge_outlined)),
      ]),
    ]);
  }

  Widget _editBox() {
    final ranks = stationOfficerRanks(widget.headDesignation)
        .map(designationForRankCode)
        .toList();
    // Keep the officer's current rank selectable even if it isn't offered
    if (_rank != null && !ranks.contains(_rank)) ranks.insert(0, _rank!);
    return Column(children: [
      _cell('Government email (can\'t be changed)', _s('email'),
          icon: Icons.lock_outline_rounded, first: true),
      _cell('Mobile number', '',
          icon: Icons.phone_outlined,
          child: _input(_mobileCtrl, '98XXXXXXXX',
              keyboard: TextInputType.phone, maxLength: 10)),
      _cell('Personal email', '',
          icon: Icons.mail_outline_rounded,
          child: _input(_personalEmailCtrl, 'name@gmail.com',
              keyboard: TextInputType.emailAddress)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: _cell('Role', '',
              icon: Icons.admin_panel_settings_outlined,
              child: _dropdown<String>(
                key: const ValueKey('edit-role'),
                value: _role,
                items: {
                  for (final e in stationOfficerRoles.entries) e.key: e.value
                },
                onChanged: (v) => setState(() => _role = v),
              )),
        ),
        Expanded(
          child: _cell('Rank', '',
              icon: Icons.shield_outlined,
              child: _dropdown<String>(
                key: const ValueKey('edit-rank'),
                value: _rank,
                hint: 'Select rank',
                items: {for (final r in ranks) r: r},
                onChanged: (v) => setState(() => _rank = v),
              )),
        ),
      ]),
    ]);
  }

  Widget _jurisdictionBox() {
    final roleId = _s('role_id');
    // Which units apply comes from the role, never from the rank text
    final isStateLevel = roleId.contains('state') ||
        roleId.contains('dgp') ||
        roleId.contains('master') ||
        roleId == 'super_admin' ||
        roleId == 'admin';
    final isDivLevel = roleId.contains('div') ||
        const {'district_admin', 'city_admin', 'sp', 'cp', 'dcp'}
            .contains(roleId);
    final divName = _s('division_name');
    final divisionStations = (_o['additional_stations'] as List?)
            ?.map((s) => s.toString())
            .where((s) => s.trim().isNotEmpty)
            .toList() ??
        const <String>[];
    const na = 'Not applicable';
    return Column(children: [
      // Largest area first: state, district, division, station
      _cell('State', 'Maharashtra (MH)', first: true),
      _cell('District / city',
          _district.isNotEmpty ? _district : (isStateLevel ? na : '')),
      _cell(
          'Division', divName.isNotEmpty ? divName : (isStateLevel ? na : '')),
      _cell(
        divisionStations.isNotEmpty ? 'Division stations' : 'Police station',
        divisionStations.isNotEmpty
            ? divisionStations.join(', ')
            : _station.isNotEmpty
                ? _station
                : ((isStateLevel || isDivLevel) ? na : ''),
      ),
    ]);
  }

  Widget _input(TextEditingController c, String hint,
          {TextInputType? keyboard,
          int? maxLength,
          bool obscure = false,
          Widget? suffix}) =>
      TextField(
        controller: c,
        keyboardType: keyboard,
        maxLength: maxLength,
        obscureText: obscure,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        style: GoogleFonts.poppins(fontSize: 13, color: _ink),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.poppins(fontSize: 13, color: _muted),
          counterText: '',
          isDense: true,
          suffixIcon: suffix,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
        ),
      );

  Widget _dropdown<T>(
          {required Key key,
          required T? value,
          required Map<T, String> items,
          required ValueChanged<T?> onChanged,
          String? hint}) =>
      DropdownButtonFormField<T>(
        key: key,
        initialValue: value,
        isExpanded: true,
        hint: hint == null
            ? null
            : Text(hint,
                style: GoogleFonts.poppins(fontSize: 13, color: _muted)),
        style: GoogleFonts.poppins(fontSize: 13, color: _ink),
        decoration: InputDecoration(
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
        ),
        items: [
          for (final e in items.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: onChanged,
      );

  Widget _panel(IconData icon, String title, List<Widget> children,
          {bool danger = false}) =>
      Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: danger ? const Color(0xFFFEF2F2) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: danger
                  ? _red.withValues(alpha: 0.35)
                  : const Color(0xFFCBD5E1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(icon, size: 16, color: danger ? _red : _ink),
              const SizedBox(width: 6),
              Expanded(
                child: Text(title,
                    style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: danger ? _red : _ink)),
              ),
            ]),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text,
            style: GoogleFonts.poppins(
                fontSize: 12, fontWeight: FontWeight.w600, color: _ink)),
      );

  Widget _hint(String text) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child:
            Text(text, style: GoogleFonts.poppins(fontSize: 11, color: _sub)),
      );

  Widget _passwordPanel() {
    final toggle = IconButton(
      tooltip: _showPassword ? 'Hide password' : 'Show password',
      visualDensity: VisualDensity.compact,
      icon: Icon(
          _showPassword
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
          size: 18),
      onPressed: () => setState(() => _showPassword = !_showPassword),
    );
    return _panel(Icons.key_outlined,
        'Set a new password for ${_name.isEmpty ? 'this officer' : _name}', [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _label('New password'),
            _input(_pw1Ctrl, 'New password',
                obscure: !_showPassword,
                suffix: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Generate a password',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    onPressed: () => setState(() {
                      final p = generateOfficerPassword();
                      _pw1Ctrl.text = p;
                      _pw2Ctrl.text = p;
                      _showPassword = true;
                      _error = null;
                    }),
                  ),
                  toggle,
                ])),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _label('Confirm password'),
            _input(_pw2Ctrl, 'Type it again', obscure: !_showPassword),
          ]),
        ),
      ]),
      _hint('The officer signs in with this password next time. '
          'Share it with them in person.'),
    ]);
  }

  Widget _transferPanel() {
    return _panel(
        Icons.swap_horiz_rounded,
        'Transfer ${_name.isEmpty ? 'this officer' : _name} to another station',
        [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('From'),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 11),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Text(_station.isEmpty ? '—' : _station,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              GoogleFonts.poppins(fontSize: 13, color: _sub)),
                    ),
                  ]),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('To police station'),
                    _loadingStations
                        ? const Padding(
                            padding: EdgeInsets.all(10),
                            child: Center(
                                child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))))
                        : _dropdown<String>(
                            key: ValueKey('to-${_stations.length}'),
                            value: _toStation,
                            hint: _stations.isEmpty
                                ? 'No stations found'
                                : 'Select station',
                            items: {for (final s in _stations) s: s},
                            onChanged: (v) => setState(() {
                              _toStation = v;
                              _error = null;
                            }),
                          ),
                  ]),
            ),
          ]),
          const SizedBox(height: 10),
          _label('Reason'),
          _input(_reasonCtrl, 'Transfer order no. and reason'),
          _hint('The receiving station\'s head approves the transfer. '
              'Until then, the officer stays here.'),
        ]);
  }

  Widget _deactivatePanel() => _panel(
        Icons.warning_amber_rounded,
        'Deactivate ${_name.isEmpty ? 'this officer' : _name}?',
        [
          Text(
              'They\'ll be signed out and can\'t sign in until you activate '
              'the account again. Their cases and records stay as they are.',
              style: GoogleFonts.poppins(fontSize: 12, color: _red)),
        ],
        danger: true,
      );

  Widget _documents() {
    Widget tile(String label, String url, IconData icon) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: url.isEmpty
                ? null
                : () => showDialog(
                      context: context,
                      builder: (_) => Dialog(
                        child: InteractiveViewer(
                          child: Image.network(url,
                              errorBuilder: (_, __, ___) => const Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Text('Image could not load'))),
                        ),
                      ),
                    ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Row(children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6)),
                  clipBehavior: Clip.antiAlias,
                  child: url.isNotEmpty
                      ? Image.network(url,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Icon(icon, size: 18, color: _muted))
                      : Icon(icon, size: 18, color: _muted),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _ink)),
                      Text(url.isEmpty ? 'Not submitted' : 'Tap to view',
                          style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: url.isEmpty ? _muted : AppColors.navyMid)),
                    ],
                  ),
                ),
              ]),
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          const Icon(Icons.description_outlined, size: 14, color: _sub),
          const SizedBox(width: 6),
          Text('DOCUMENTS',
              style: GoogleFonts.poppins(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: _sub)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          tile('Profile photo', _s('photo_url'), Icons.portrait_rounded),
          const SizedBox(width: 12),
          tile('Official ID card', _s('id_card_url'), Icons.badge_outlined),
        ]),
      ],
    );
  }

  // ── Footers ──

  BoxDecoration get _footerBox => const BoxDecoration(
        color: Color(0xFFF8FAFC),
        border: Border(top: BorderSide(color: _line)),
      );

  ButtonStyle _outlined(Color fg, {Color? side}) => OutlinedButton.styleFrom(
        foregroundColor: fg,
        side: BorderSide(color: side ?? const Color(0xFFCBD5E1)),
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle:
            GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      );

  Widget _manageFooter() {
    if (_mode != _Mode.view) {
      final danger = _mode == _Mode.deactivate;
      final label = switch (_mode) {
        _Mode.edit => 'Save changes',
        _Mode.password => 'Update password',
        _Mode.transfer => 'Send transfer request',
        _Mode.deactivate => 'Deactivate',
        _Mode.view => '',
      };
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: _footerBox,
        child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          OutlinedButton(
            onPressed: _saving
                ? null
                : () => setState(() {
                      _mode = _Mode.view;
                      _error = null;
                    }),
            style: _outlined(_ink),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _saving ? null : _confirm,
            style: FilledButton.styleFrom(
              backgroundColor: danger ? _red : AppColors.navyDark,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 38),
              textStyle: GoogleFonts.poppins(
                  fontSize: 12.5, fontWeight: FontWeight.w600),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            icon: _saving
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_rounded, size: 16),
            label: Text(label),
          ),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: _footerBox,
      child: Row(children: [
        Expanded(
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: _saving ? null : () => _open(_Mode.edit),
              style: _outlined(_ink),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit'),
            ),
            OutlinedButton.icon(
              onPressed:
                  _saving || !_isActive ? null : () => _open(_Mode.transfer),
              style: _outlined(_ink),
              icon: const Icon(Icons.swap_horiz_rounded, size: 16),
              label: const Text('Transfer'),
            ),
            OutlinedButton.icon(
              onPressed: _saving ? null : () => _open(_Mode.password),
              style: _outlined(_ink),
              icon: const Icon(Icons.key_outlined, size: 16),
              label: const Text('Change password'),
            ),
          ]),
        ),
        const SizedBox(width: 8),
        if (_isActive)
          OutlinedButton.icon(
            onPressed: _saving ? null : () => _open(_Mode.deactivate),
            style: _outlined(_red, side: _red.withValues(alpha: 0.4)),
            icon: const Icon(Icons.person_off_outlined, size: 16),
            label: const Text('Deactivate'),
          )
        else
          OutlinedButton.icon(
            onPressed: _saving ? null : () => _setStatus('activate'),
            style: _outlined(_green, side: _green.withValues(alpha: 0.4)),
            icon: _saving
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.how_to_reg_outlined, size: 16),
            label: const Text('Activate'),
          ),
      ]),
    );
  }

  Widget _reviewFooter() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: _footerBox,
      child: Row(
        children: [
          if (widget.onReject != null)
            Expanded(
              child: SizedBox(
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: widget.isBusy
                      ? null
                      : () {
                          Navigator.pop(context);
                          widget.onReject!(_uid, _name);
                        },
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: Text('Reject Request',
                      style: GoogleFonts.poppins(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.dangerRed,
                    side: BorderSide(
                        color: AppColors.dangerRed.withValues(alpha: 0.4)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ),
          if (widget.onReject != null && widget.onApprove != null)
            const SizedBox(width: 12),
          if (widget.onApprove != null)
            Expanded(
              child: SizedBox(
                height: 44,
                child: FilledButton.icon(
                  onPressed: widget.isBusy
                      ? null
                      : () {
                          Navigator.pop(context);
                          widget.onApprove!(_uid, _name);
                        },
                  icon: widget.isBusy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check_rounded, size: 16),
                  label: Text('Approve Officer',
                      style: GoogleFonts.poppins(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.successGreen,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The code saved for a rank from the list ("HC / WHC" -> HC, "PSI" -> PSI).
String designationForRankCode(String rank) => rank.split('/').first.trim();
