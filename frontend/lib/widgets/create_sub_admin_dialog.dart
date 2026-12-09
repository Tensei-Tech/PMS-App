import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../services/case_service.dart';
import '../theme/app_theme.dart';
import '../utils/police_hierarchy_helper.dart';

/// Modal Dialog for State Super Admin and District Admin to Onboard Sub-Admins and Station Heads.
class CreateSubAdminDialog extends StatefulWidget {
  const CreateSubAdminDialog({super.key});

  static Future<void> show(BuildContext context) async {
    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => const CreateSubAdminDialog(),
    );
  }

  @override
  State<CreateSubAdminDialog> createState() => _CreateSubAdminDialogState();
}

class _CreateSubAdminDialogState extends State<CreateSubAdminDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _badgeCtrl = TextEditingController();
  final _divisionCtrl = TextEditingController();
  // A division is a group of two or more police stations of the district.
  final Set<String> _divisionStations = {};
  final _divisionStationsCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stationCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController(text: 'Admin@123');

  bool _obscurePassword = true;

  String? _selectedRole = 'District Admin';
  String? _selectedDesignation = 'CP';
  String? _selectedDistrict = 'Pune';
  String? _selectedStation;

  List<String> _dbDistricts = [];
  List<String> _dbStations = [];
  bool _isLoadingLocations = true;

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      setState(() {
        _selectedRole = _getAllowedRoleOptions(auth).first;
        _selectedDesignation =
            _getDesignationOptionsForRole(_selectedRole).first;
      });
      _fetchDistrictsFromDB();
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _emailCtrl.dispose();
    _badgeCtrl.dispose();
    _divisionCtrl.dispose();
    _divisionStationsCtrl.dispose();
    _cityCtrl.dispose();
    _stationCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  /// Fetch dynamic Districts list from PostgreSQL DB: GET /api/districts/
  Future<void> _fetchDistrictsFromDB() async {
    setState(() => _isLoadingLocations = true);
    try {
      final data = await CaseService().fetchDistricts();
      var list = data
          .map((e) => (e['name'] ?? '').toString().trim())
          .where((s) => s.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

      if (!mounted) return;
      // District and division admins onboard only inside their own district.
      final auth = context.read<AuthProvider>();
      if (_districtIsFixed(auth)) {
        list = [auth.district];
      }
      if (list.isNotEmpty) {
        setState(() {
          _dbDistricts = list;
          _selectedDistrict = _dbDistricts.first;
          _isLoadingLocations = false;
        });
        _fetchStations(_selectedDistrict!);
        return;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CreateSubAdminDialog] Error fetching districts: $e');
      }
    }
    if (!mounted) return;
    setState(() => _isLoadingLocations = false);
  }

  /// Fetch the Stations of a District from DB: GET /api/stations/?district_id=...
  Future<void> _fetchStations(String district) async {
    try {
      final stnsData = await CaseService().fetchStations(districtId: district);
      List<String> stns = stnsData
          .map((s) => (s['name'] ?? '').toString().trim())
          .where((n) => n.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

      if (!mounted) return;
      setState(() {
        _dbStations = stns;
        if (_dbStations.isNotEmpty) {
          _selectedStation = _dbStations.first;
        }
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CreateSubAdminDialog] Error fetching stations: $e');
      }
    }
  }

  // The role decides, as on the server: a city or district admin with
  // designation DG is not a state admin.
  bool _isStateCaller(AuthProvider auth) =>
      PoliceHierarchyHelper.adminLevelOf(auth.designation, auth.roleId) ==
      AdminLevel.stateAdmin;

  /// Only a Station Head has a Badge / Buckle No.; District, Division and
  /// City Admins are created without one.
  bool get _asksBadge => _selectedRole == 'Station Head';

  /// A city (police commissionerate) admin works like a district admin; the
  /// city is kept as their district until cities get their own list.
  bool _isCityCaller(AuthProvider auth) =>
      !_isStateCaller(auth) && auth.roleId.toLowerCase() == 'city_admin';

  bool _isDistrictCaller(AuthProvider auth) =>
      !_isStateCaller(auth) &&
      ['district_admin', 'city_admin'].contains(auth.roleId.toLowerCase());

  bool _isDivisionCaller(AuthProvider auth) =>
      !_isStateCaller(auth) &&
      !_isDistrictCaller(auth) &&
      ['division_admin', 'supervisor'].contains(auth.roleId.toLowerCase());

  /// Each admin onboards only the levels below them, in the order
  /// state > district or city > division (a sub-division) > station:
  /// state -> district, city, division, station head; district or city ->
  /// division, station head; division -> station head.
  List<String> _getAllowedRoleOptions(AuthProvider auth) {
    if (_isStateCaller(auth)) {
      return ['District Admin', 'City Admin', 'Division Admin', 'Station Head'];
    }
    if (_isDistrictCaller(auth)) {
      return ['Division Admin', 'Station Head'];
    }
    return ['Station Head'];
  }

  /// City designations: for a City Admin and everyone a city admin onboards.
  static const _cityDesignations = [
    'DG',
    'ADG',
    'CP',
    'Jt.CP',
    'Addl. CP',
    'DCP',
    'ACP',
    'PI',
    'API',
    'PSI',
  ];

  /// District designations: for a District Admin and everyone a district
  /// admin onboards.
  static const _districtDesignations = [
    'DG',
    'ADG',
    'IG',
    'DIG',
    'SP',
    'Addl. SP',
    'SDPO',
    'PI',
    'API',
    'PSI',
  ];

  /// A City Admin account itself is held by a CP, Jt.CP or Addl. CP only.
  static const _cityAdminDesignations = ['CP', 'Jt.CP', 'Addl. CP'];

  /// A Division Admin account itself is held by a DCP, an ACP or an SDPO only.
  static const _divisionAdminDesignations = ['DCP', 'ACP', 'SDPO'];

  /// A Station Head is a PI, an API or a PSI only (on both the city and the
  /// district lists, so the same for every caller).
  static const _stationHeadDesignations = ['PI', 'API', 'PSI'];

  /// A District Admin account itself is held by an SP or an Addl. SP only,
  /// offered as one option.
  static const _districtAdminDesignations = ['SP/Addl. SP'];

  /// The station of a new station head: picked from the DB list, or typed
  /// when the district or city has no stations in the DB yet.
  String _stationFor() =>
      _dbStations.isEmpty ? _stationCtrl.text.trim() : (_selectedStation ?? '');

  /// District and division admins onboard only inside their own district.
  bool _districtIsFixed(AuthProvider auth) =>
      (_isDistrictCaller(auth) || _isDivisionCaller(auth)) &&
      auth.district.isNotEmpty;

  /// The sub-division the new account belongs to: the one typed for a new
  /// division admin, or a division admin's own for their station heads.
  String _divisionFor(AuthProvider auth) {
    if (_selectedRole == 'Division Admin') return _divisionCtrl.text.trim();
    if (_isDivisionCaller(auth)) return auth.divisionName;
    return '';
  }

  bool _showsDivisionPicker(AuthProvider auth) =>
      _selectedRole == 'Division Admin';

  List<String> _getDesignationOptionsForRole(String? role) {
    final auth = context.read<AuthProvider>();
    // A Division Admin is a DCP or ACP (under a city) or an SDPO (under a
    // district): a city or district admin sees only their own ones.
    if (role == 'Division Admin') {
      if (_isCityCaller(auth)) {
        return _divisionAdminDesignations
            .where(_cityDesignations.contains)
            .toList();
      }
      if (auth.roleId.toLowerCase() == 'district_admin') {
        return _divisionAdminDesignations
            .where(_districtDesignations.contains)
            .toList();
      }
      return _divisionAdminDesignations;
    }
    if (role == 'Station Head') return _stationHeadDesignations;
    if (role == 'City Admin') return _cityAdminDesignations;
    if (_isCityCaller(auth)) {
      return _cityDesignations;
    }
    if (role == 'District Admin') return _districtAdminDesignations;
    if (auth.roleId.toLowerCase() == 'district_admin') {
      return _districtDesignations;
    }
    // A division admin sits under a city or a district: either list.
    if (role == 'Division Admin') {
      return {..._cityDesignations, ..._districtDesignations}.toList();
    }
    AdminLevel level = AdminLevel.stationAdmin;
    if (role == 'State Admin' || role == 'State Super Admin') {
      level = AdminLevel.stateAdmin;
    } else if (role == 'District Admin') {
      level = AdminLevel.districtAdmin;
    } else if (role == 'Division Admin') {
      level = AdminLevel.divisionAdmin;
    } else if (role == 'Station Head' || role == 'Station Admin') {
      level = AdminLevel.stationAdmin;
    }
    return PoliceHierarchyHelper.getAllowedDesignations(level);
  }

  /// The police stations the new division is made of: ticked from the
  /// district's list, or typed (comma-separated) when it has none on record.
  List<String> _divisionStationList() {
    if (_dbStations.isNotEmpty) return _divisionStations.toList();
    return _divisionStationsCtrl.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
  }

  Widget _buildDivisionStationsPicker({bool compact = false}) {
    if (_dbStations.isEmpty) {
      return TextFormField(
        controller: _divisionStationsCtrl,
        style: GoogleFonts.poppins(fontSize: 12.5),
        decoration: _buildInputDecoration(
            hintText: 'Station names, separated by commas',
            prefixIcon: Icons.local_police_outlined,
            compact: compact),
      );
    }
    // A dropdown-style field: shows the picked stations and opens a
    // searchable check-box list.
    final picked = _dbStations.where(_divisionStations.contains).toList();
    return InkWell(
      onTap: _openDivisionStationsDropdown,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: _buildInputDecoration(
          prefixIcon: Icons.local_police_outlined,
          suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
          compact: compact,
        ),
        child: Text(
          picked.isEmpty ? 'Select police stations' : picked.join(', '),
          maxLines: compact ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            fontSize: 12.5,
            color: picked.isEmpty ? Colors.grey.shade500 : AppColors.navyDark,
          ),
        ),
      ),
    );
  }

  Future<void> _openDivisionStationsDropdown() async {
    final selection = Set<String>.from(_divisionStations);
    String query = '';
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final shown = _dbStations
              .where((st) => st.toLowerCase().contains(query.toLowerCase()))
              .toList();
          return AlertDialog(
            title: Text('Police stations in this division',
                style: GoogleFonts.poppins(
                    fontSize: 14, fontWeight: FontWeight.w700)),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420, maxHeight: 420),
              child: SizedBox(
                width: double.maxFinite,
                child: Column(
                  children: [
                    TextField(
                      onChanged: (v) => setLocal(() => query = v),
                      style: GoogleFonts.poppins(fontSize: 12.5),
                      decoration: _buildInputDecoration(
                          hintText: 'Search stations',
                          prefixIcon: Icons.search_rounded),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView(
                        children: shown
                            .map((st) => CheckboxListTile(
                                  dense: true,
                                  value: selection.contains(st),
                                  title: Text(st,
                                      style:
                                          GoogleFonts.poppins(fontSize: 12.5)),
                                  onChanged: (on) => setLocal(() => on == true
                                      ? selection.add(st)
                                      : selection.remove(st)),
                                ))
                            .toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, selection),
                child: Text('Done (${selection.length} selected)'),
              ),
            ],
          );
        },
      ),
    );
    if (result != null && mounted) {
      setState(() => _divisionStations
        ..clear()
        ..addAll(result));
    }
  }

  /// A dropdown-style field that opens a list with a search box: for the
  /// long district and police station lists.
  Widget _buildSearchablePicker({
    required String title,
    required List<String> items,
    required String? value,
    required IconData icon,
    required ValueChanged<String> onChanged,
    bool compact = false,
  }) {
    final shown = _getValidValue(items, value);
    return InkWell(
      onTap: () async {
        final picked = await _openSearchPicker(title, items, shown);
        if (picked != null && mounted) onChanged(picked);
      },
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: _buildInputDecoration(
          prefixIcon: icon,
          suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
          compact: compact,
        ),
        child: Text(
          shown ?? 'Select',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            fontSize: 12.5,
            color: shown == null ? Colors.grey.shade500 : AppColors.navyDark,
          ),
        ),
      ),
    );
  }

  Future<String?> _openSearchPicker(
      String title, List<String> items, String? current) {
    String query = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final q = query.trim().toLowerCase();
          final shown =
              items.where((it) => it.toLowerCase().contains(q)).toList();
          return AlertDialog(
            title: Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 14, fontWeight: FontWeight.w700)),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420, maxHeight: 420),
              child: SizedBox(
                width: double.maxFinite,
                child: Column(
                  children: [
                    TextField(
                      autofocus: true,
                      onChanged: (v) => setLocal(() => query = v),
                      style: GoogleFonts.poppins(fontSize: 12.5),
                      decoration: _buildInputDecoration(
                          hintText: 'Search', prefixIcon: Icons.search_rounded),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: shown.isEmpty
                          ? Center(
                              child: Text('No match',
                                  style: GoogleFonts.poppins(
                                      fontSize: 12.5,
                                      color: Colors.grey.shade500)))
                          : ListView(
                              children: shown
                                  .map((it) => ListTile(
                                        dense: true,
                                        title: Text(it,
                                            style: GoogleFonts.poppins(
                                                fontSize: 12.5)),
                                        trailing: it == current
                                            ? const Icon(Icons.check_rounded,
                                                color: AppColors.navyDark)
                                            : null,
                                        onTap: () => Navigator.pop(ctx, it),
                                      ))
                                  .toList(),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel')),
            ],
          );
        },
      ),
    );
  }

  Future<void> _submitOnboarding() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedRole == 'Division Admin' &&
        _divisionStationList().length < 2) {
      setState(() => _errorMessage =
          'Select at least two police stations for the division.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final auth = context.read<AuthProvider>();
      final payload = {
        "email": _emailCtrl.text.trim().toLowerCase(),
        "password": _passwordCtrl.text.trim(),
        "full_name": _nameCtrl.text.trim(),
        "phone": _mobileCtrl.text.replaceAll(RegExp(r'\D'), ''),
        "badge_number": _asksBadge ? _badgeCtrl.text.trim() : "",
        "designation": _selectedDesignation ?? "PI",
        "role_id":
            _selectedRole?.toLowerCase().replaceAll(" ", "_") ?? "officer",
        "state_code": auth.stateCode.isNotEmpty ? auth.stateCode : "MH",
        // A city admin's city goes in 'district' until cities get a list.
        "district": _selectedRole == 'City Admin'
            ? _cityCtrl.text.trim()
            : (_selectedDistrict ?? "Pune"),
        "division_name": _divisionFor(auth),
        "zone": _selectedRole == 'Division Admin' ? _divisionFor(auth) : null,
        "station_name": _selectedRole == 'Station Head' ? _stationFor() : "",
        if (_selectedRole == 'Division Admin')
          "division_stations": _divisionStationList(),
      };

      // Send the admin's own token: the backend activates the account at once
      // only when the logged-in admin is allowed to approve it.
      final token = await ApiService().getAuthToken();
      final response = await http.post(
        Uri.parse(ApiConfig.authRegister),
        headers: {
          'Content-Type': 'application/json',
          if (token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        },
        body: json.encode(payload),
      );

      if (!mounted) return;

      if (response.statusCode == 201 || response.statusCode == 200) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Successfully assigned ${_nameCtrl.text.trim()} as $_selectedRole!'),
            backgroundColor: AppColors.successGreen,
          ),
        );
      } else if (response.statusCode == 202) {
        // Saved and waiting in Pending Approvals, for this admin or anyone
        // above them in the area to approve.
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '${_nameCtrl.text.trim()} was created. Approve it in Officer Approvals (Pending).'),
            backgroundColor: Colors.orange.shade800,
          ),
        );
      } else {
        final data = json.decode(response.body);
        setState(() {
          _isSubmitting = false;
          _errorMessage = data['error'] ?? 'Failed to assign sub-admin.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Connection error: $e';
      });
    }
  }

  String? _getValidValue(List<String>? list, String? selected) {
    if (list == null || list.isEmpty) return null;
    if (selected != null && list.contains(selected)) {
      return selected;
    }
    return list.first;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final allowedRoles = _getAllowedRoleOptions(auth);
    final screenWidth = MediaQuery.of(context).size.width;
    final isNarrowScreen = screenWidth < 620;

    final roleField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel(isNarrowScreen ? 'Role Level' : 'Admin Role Level'),
        DropdownButtonFormField<String>(
          initialValue: _getValidValue(allowedRoles, _selectedRole),
          isExpanded: true,
          items: allowedRoles
              .map((r) => DropdownMenuItem(
                  value: r,
                  child: Text(r,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(fontSize: 12.5))))
              .toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _selectedRole = val;
                _selectedDesignation = _getDesignationOptionsForRole(val).first;
              });
            }
          },
          decoration: _buildInputDecoration(
            prefixIcon: Icons.military_tech_outlined,
            compact: isNarrowScreen,
          ),
        ),
      ],
    );

    final designationField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel(isNarrowScreen ? 'Rank' : 'Police Rank / Designation'),
        DropdownButtonFormField<String>(
          initialValue: _getValidValue(
              _getDesignationOptionsForRole(_selectedRole),
              _selectedDesignation),
          isExpanded: true,
          items: _getDesignationOptionsForRole(_selectedRole)
              .map((d) => DropdownMenuItem(
                  value: d,
                  child: Text(d,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(fontSize: 12.5))))
              .toList(),
          onChanged: (val) => setState(() => _selectedDesignation = val),
          decoration: _buildInputDecoration(
            prefixIcon: Icons.badge_outlined,
            compact: isNarrowScreen,
          ),
        ),
      ],
    );

    final districtOrCityField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel(_selectedRole == 'City Admin'
            ? 'City (Police Commissionerate)'
            : (isNarrowScreen
                ? 'Assigned District (DB)'
                : 'Assigned District Jurisdiction (DB)')),
        if (_selectedRole == 'City Admin')
          // Cities have no list in the DB yet: type it.
          TextFormField(
            controller: _cityCtrl,
            style: GoogleFonts.poppins(fontSize: 12.5),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter the city' : null,
            decoration: _buildInputDecoration(
              hintText: 'City name, e.g. Pune City',
              prefixIcon: Icons.location_city_outlined,
              compact: isNarrowScreen,
            ),
          )
        else if (_isLoadingLocations)
          const SizedBox(
            height: 38,
            child: Center(
                child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppColors.navyDark))),
          )
        else
          _buildSearchablePicker(
            title: 'Select district',
            items: _dbDistricts,
            value: _selectedDistrict,
            icon: Icons.location_city_outlined,
            compact: isNarrowScreen,
            onChanged: (val) {
              setState(() {
                _selectedDistrict = val;
                // Stations belong to one district.
                _divisionStations.clear();
              });
              _fetchStations(val);
            },
          ),
      ],
    );

    final divisionNameField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel(isNarrowScreen
            ? 'Sub-Division Name'
            : 'Sub-Division Name (within the district)'),
        TextFormField(
          controller: _divisionCtrl,
          style: GoogleFonts.poppins(fontSize: 12.5),
          validator: (v) => (v == null || v.trim().isEmpty)
              ? 'Enter the sub-division name'
              : null,
          decoration: _buildInputDecoration(
            hintText: 'e.g. Shirdi Sub-Division',
            prefixIcon: Icons.hub_outlined,
            compact: isNarrowScreen,
          ),
        ),
      ],
    );

    final divisionStationsField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel(isNarrowScreen
            ? 'Stations (${_divisionStationList().length})'
            : 'Police Stations in this Division (select 2 or more) — ${_divisionStationList().length} selected'),
        _buildDivisionStationsPicker(compact: isNarrowScreen),
      ],
    );

    final stationField = _dbStations.isEmpty
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildInputLabel('Police Station Name'),
              TextFormField(
                controller: _stationCtrl,
                style: GoogleFonts.poppins(fontSize: 12.5),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Enter the police station'
                    : null,
                decoration: _buildInputDecoration(
                  hintText: 'e.g. Shivajinagar Police Station',
                  prefixIcon: Icons.local_police_outlined,
                  compact: isNarrowScreen,
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildInputLabel(isNarrowScreen
                  ? 'Police Station (DB)'
                  : 'Assigned Police Station (DB)'),
              _buildSearchablePicker(
                title: 'Select police station',
                items: _dbStations,
                value: _selectedStation,
                icon: Icons.local_police_outlined,
                compact: isNarrowScreen,
                onChanged: (val) => setState(() => _selectedStation = val),
              ),
            ],
          );

    final nameField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel(
            isNarrowScreen ? 'Officer Full Name' : 'Officer Full Name'),
        TextFormField(
          controller: _nameCtrl,
          style: GoogleFonts.poppins(fontSize: 12.5),
          decoration: _buildInputDecoration(
            hintText: 'e.g. Ramesh K. Patil',
            prefixIcon: Icons.person_rounded,
            compact: isNarrowScreen,
          ),
          validator: (v) =>
              v == null || v.trim().isEmpty ? 'Full name is required' : null,
        ),
      ],
    );

    final mobileField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel('Mobile Number'),
        TextFormField(
          controller: _mobileCtrl,
          keyboardType: TextInputType.phone,
          style: GoogleFonts.poppins(fontSize: 12.5),
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10)
          ],
          decoration: _buildInputDecoration(
            hintText: '10-digit no.',
            prefixIcon: Icons.phone_android_rounded,
            compact: isNarrowScreen,
          ),
          validator: (v) =>
              v == null || v.length != 10 ? 'Enter 10-digits' : null,
        ),
      ],
    );

    final badgeField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel(isNarrowScreen ? 'Badge No.' : 'Badge / Buckle No.'),
        TextFormField(
          controller: _badgeCtrl,
          style: GoogleFonts.poppins(fontSize: 12.5),
          decoration: _buildInputDecoration(
            hintText: 'e.g. MH-1244',
            prefixIcon: Icons.pin_outlined,
            compact: isNarrowScreen,
          ),
        ),
      ],
    );

    final emailField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel(
            isNarrowScreen ? 'Government Email' : 'Government Email Address'),
        TextFormField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          style: GoogleFonts.poppins(fontSize: 12.5),
          decoration: _buildInputDecoration(
            hintText: 'officer@mahapolice.gov.in',
            prefixIcon: Icons.alternate_email_rounded,
            compact: isNarrowScreen,
          ),
          validator: (v) =>
              v == null || !v.contains('@') ? 'Enter valid email' : null,
        ),
      ],
    );

    final passwordField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel('Login Password'),
        TextFormField(
          controller: _passwordCtrl,
          obscureText: _obscurePassword,
          style: GoogleFonts.poppins(fontSize: 12.5),
          decoration: _buildInputDecoration(
            hintText:
                isNarrowScreen ? 'Min 6 chars' : 'Initial access password',
            prefixIcon: Icons.lock_outline_rounded,
            compact: isNarrowScreen,
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 17,
                color: AppColors.lightSubText,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
          validator: (v) =>
              v == null || v.length < 6 ? 'Min 6 characters' : null,
        ),
      ],
    );

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 12,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrowScreen ? 12 : 20,
        vertical: isNarrowScreen ? 10 : 24,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: isNarrowScreen
                  ? const EdgeInsets.fromLTRB(14, 12, 14, 12)
                  : const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Bar
                    Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(isNarrowScreen ? 7 : 9),
                          decoration: BoxDecoration(
                            gradient: AppColors.primaryGradient,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.navyMid.withValues(alpha: 0.2),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.admin_panel_settings_rounded,
                            color: Colors.white,
                            size: isNarrowScreen ? 19 : 22,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Create Sub-Admin',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.poppins(
                                  fontSize: isNarrowScreen ? 15 : 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navyDark,
                                ),
                              ),
                              Text(
                                _isStateCaller(auth)
                                    ? 'State Super Admin Provisioning Portal'
                                    : _isDivisionCaller(auth)
                                        ? 'Division Command Provisioning Portal'
                                        : 'District Command Provisioning Portal',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.poppins(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.lightSubText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded, size: 19),
                          tooltip: 'Close',
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.grey.shade100,
                            padding: const EdgeInsets.all(6),
                            minimumSize: const Size(32, 32),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: isNarrowScreen ? 8 : 14),
                    const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    SizedBox(height: isNarrowScreen ? 8 : 14),

                    // Error Alert (if any)
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        margin:
                            EdgeInsets.only(bottom: isNarrowScreen ? 8 : 12),
                        decoration: BoxDecoration(
                          color: AppColors.dangerRed.withValues(alpha: 0.08),
                          border: Border.all(
                              color:
                                  AppColors.dangerRed.withValues(alpha: 0.3)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline_rounded,
                                size: 16, color: AppColors.dangerRed),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: GoogleFonts.poppins(
                                    fontSize: 11.5,
                                    color: AppColors.dangerRed,
                                    fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isCompact = constraints.maxWidth < 620;

                        if (isCompact) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionHeader(Icons.account_tree_outlined,
                                  'Jurisdiction & Hierarchy'),
                              const SizedBox(height: 6),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: roleField),
                                  const SizedBox(width: 8),
                                  Expanded(child: designationField),
                                ],
                              ),
                              const SizedBox(height: 6),
                              districtOrCityField,
                              if (_showsDivisionPicker(auth)) ...[
                                const SizedBox(height: 6),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: divisionNameField),
                                    const SizedBox(width: 8),
                                    Expanded(child: divisionStationsField),
                                  ],
                                ),
                              ] else if (_selectedRole == 'Station Head') ...[
                                const SizedBox(height: 6),
                                stationField,
                              ],
                              const SizedBox(height: 10),
                              _buildSectionHeader(Icons.person_outline_rounded,
                                  'Officer Identity & Credentials'),
                              const SizedBox(height: 6),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 6, child: nameField),
                                  if (_asksBadge) ...[
                                    const SizedBox(width: 8),
                                    Expanded(flex: 4, child: badgeField),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: mobileField),
                                  const SizedBox(width: 8),
                                  Expanded(child: passwordField),
                                ],
                              ),
                              const SizedBox(height: 6),
                              emailField,
                            ],
                          );
                        }

                        final leftColumn = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildSectionHeader(Icons.account_tree_outlined,
                                'Jurisdiction & Hierarchy'),
                            const SizedBox(height: 10),
                            roleField,
                            const SizedBox(height: 10),
                            designationField,
                            const SizedBox(height: 10),
                            districtOrCityField,
                            const SizedBox(height: 10),
                            if (_showsDivisionPicker(auth)) ...[
                              divisionNameField,
                              const SizedBox(height: 10),
                              divisionStationsField,
                            ] else if (_selectedRole == 'Station Head') ...[
                              stationField,
                            ] else ...[
                              _buildInputLabel('Jurisdiction Scope'),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: AppColors.navyDark
                                      .withValues(alpha: 0.04),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: Colors.blueGrey.shade100),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.verified_user_outlined,
                                        size: 18, color: AppColors.navyMid),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Full District Command: Supervises all divisions & stations',
                                        style: GoogleFonts.poppins(
                                            fontSize: 11.5,
                                            color: AppColors.navyDark,
                                            fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        );

                        final rightColumn = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildSectionHeader(Icons.person_outline_rounded,
                                'Officer Identity & Credentials'),
                            const SizedBox(height: 10),
                            nameField,
                            const SizedBox(height: 10),
                            // Mobile & Badge side-by-side (Badge only for a
                            // Station Head: admins have none)
                            Row(
                              children: [
                                Expanded(flex: 6, child: mobileField),
                                if (_asksBadge) ...[
                                  const SizedBox(width: 8),
                                  Expanded(flex: 5, child: badgeField),
                                ],
                              ],
                            ),
                            const SizedBox(height: 10),
                            emailField,
                            const SizedBox(height: 10),
                            passwordField,
                          ],
                        );

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: leftColumn),
                            const SizedBox(width: 20),
                            Expanded(child: rightColumn),
                          ],
                        );
                      },
                    ),

                    SizedBox(height: isNarrowScreen ? 10 : 16),
                    const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    SizedBox(height: isNarrowScreen ? 10 : 14),

                    // Actions Footer (side-by-side on all widths)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (isNarrowScreen)
                          Expanded(
                            flex: 2,
                            child: _buildCancelButton(compact: true),
                          )
                        else
                          _buildCancelButton(compact: false),
                        SizedBox(width: isNarrowScreen ? 8 : 14),
                        if (isNarrowScreen)
                          Expanded(
                            flex: 3,
                            child: _buildCreateButton(compact: true),
                          )
                        else
                          _buildCreateButton(compact: false),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCancelButton({required bool compact}) {
    return OutlinedButton(
      onPressed: _isSubmitting ? null : () => Navigator.pop(context),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.navyDark,
        side: const BorderSide(color: Color(0xFFCBD5E1)),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 20,
          vertical: compact ? 8 : 12,
        ),
        minimumSize: Size(0, compact ? 38 : 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(
        'Cancel',
        style: GoogleFonts.poppins(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.lightSubText,
        ),
      ),
    );
  }

  Widget _buildCreateButton({required bool compact}) {
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.navyDark,
        foregroundColor: Colors.white,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 22,
          vertical: compact ? 8 : 12,
        ),
        minimumSize: Size(0, compact ? 38 : 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        elevation: 0,
      ),
      onPressed: _isSubmitting ? null : _submitOnboarding,
      icon: _isSubmitting
          ? const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white))
          : const Icon(Icons.check_circle_rounded,
              color: Colors.white, size: 17),
      label: Text(
        _isSubmitting
            ? 'Provisioning...'
            : (compact ? 'Create Account' : 'Create & Provision Account'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600, fontSize: 12.5, color: Colors.white),
      ),
    );
  }

  Widget _buildSectionHeader(IconData icon, String title) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.navyMid),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.navyMid,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInputLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.poppins(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF334155),
        ),
      ),
    );
  }

  InputDecoration _buildInputDecoration({
    String? hintText,
    IconData? prefixIcon,
    Widget? suffixIcon,
    bool compact = false,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle:
          GoogleFonts.poppins(fontSize: 11.5, color: Colors.grey.shade400),
      isDense: true,
      contentPadding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 7 : 10,
      ),
      prefixIconConstraints:
          compact ? const BoxConstraints(minWidth: 32, minHeight: 32) : null,
      prefixIcon: prefixIcon != null
          ? Icon(prefixIcon,
              size: compact ? 15 : 17,
              color: AppColors.navyMid.withValues(alpha: 0.8))
          : null,
      suffixIcon: suffixIcon,
      fillColor: const Color(0xFFF8FAFC),
      filled: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.navyMid, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.dangerRed),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.dangerRed, width: 1.5),
      ),
    );
  }
}
