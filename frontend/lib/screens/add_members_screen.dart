// lib/screens/add_members_screen.dart
// Assign floating (unassigned) officers to a station — PI/API or SP/CP.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../data/maharashtra_police_stations_repository.dart';
import '../data/police_stations_repository.dart';
import '../models/user_model.dart';
import '../providers/auth_provider.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_constants.dart';
import '../widgets/modern_page_shell.dart';
import '../widgets/searchable_picker_field.dart';

/// Unified assign-officer screen (drawer: "Assign Officer" / legacy Add Members route).
class AssignOfficerScreen extends StatefulWidget {
  const AssignOfficerScreen({super.key});

  @override
  State<AssignOfficerScreen> createState() => _AssignOfficerScreenState();
}

/// Back-compat alias for existing routes.
typedef AddMembersScreen = AssignOfficerScreen;

class _AssignOfficerScreenState extends State<AssignOfficerScreen> {
  final _searchCtrl = TextEditingController();
  final _firestore = FirestoreService();
  UserModel? _result;
  bool _searching = false;
  bool _assigning = false;
  String? _searchError;

  @override
  void initState() {
    super.initState();
    MaharashtraPoliceStationsRepository.initialize();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _isSenior(AuthProvider auth) =>
      SeniorOfficerRoles.canSwitchLocation(auth.designation);

  bool _isPi(AuthProvider auth) =>
      TransferRequestRoles.isPiOrApi(auth.designation);

  void _snack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.poppins()),
        backgroundColor: color,
      ),
    );
  }

  Future<void> _search() async {
    final query = _searchCtrl.text.trim();
    if (query.isEmpty) {
      _snack(
        'Enter a mobile number or email to search.',
        AppColors.warningOrange,
      );
      return;
    }

    setState(() {
      _searching = true;
      _searchError = null;
      _result = null;
    });

    final user = await _firestore.findFloatingUserByEmailOrPhone(query);
    if (!mounted) return;

    setState(() {
      _searching = false;
      if (user == null) {
        _searchError =
            'No unassigned officer found with that exact mobile or email.';
      } else {
        _result = user;
      }
    });
  }

  Future<void> _assignPiInstant(UserModel user, AuthProvider auth) async {
    if (auth.homeStationName.trim().isEmpty) {
      _snack(
        'Your station is not set. Contact admin before assigning members.',
        AppColors.warningOrange,
      );
      return;
    }

    setState(() => _assigning = true);
    try {
      await _firestore.assignFloatingUserToStation(
        uid: user.uid,
        stationName: auth.homeStationName,
        district: auth.district,
        stationAddress: auth.stationAddress,
      );
      if (!mounted) return;
      _snack(
        '${user.name} assigned to ${auth.homeStationName}.',
        AppColors.successGreen,
      );
      setState(() {
        _result = null;
        _searchCtrl.clear();
      });
    } catch (e) {
      if (!mounted) return;
      _snack(
        'Assignment failed. Check permissions or try again.',
        AppColors.dangerRed,
      );
    } finally {
      if (mounted) setState(() => _assigning = false);
    }
  }

  Future<void> _showSeniorAssignSheet(UserModel user) async {
    String? unitType;
    String? district;
    String? station;
    const state = 'Maharashtra';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            List<String> districts = [];
            if (unitType != null) {
              if (state == 'Maharashtra') {
                final d = <String>{};
                for (final s
                    in MaharashtraPoliceStationsRepository.getAllStations()) {
                  if (s.type == unitType) d.add(s.districtName);
                }
                districts = d.toList()
                  ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
              }
            }

            List<String> stations = [];
            if (unitType != null && district != null) {
              if (state == 'Maharashtra') {
                stations = MaharashtraPoliceStationsRepository
                    .getStationNamesForSelection(
                  district: district!,
                  unitType: unitType!,
                );
              } else {
                stations = PoliceStationsRepository.forSelection(
                  unitType: unitType!,
                  state: state,
                  district: district!,
                );
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                top: AppSpacing.lg,
                bottom:
                    MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Assign station',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navyDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user.name,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: AppColors.lightSubText,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<String>(
                      initialValue: unitType,
                      decoration: InputDecoration(
                        labelText: 'Police unit type',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: PoliceStationsRepository.commissionerate,
                          child: Text('Commissionerate Police'),
                        ),
                        DropdownMenuItem(
                          value: PoliceStationsRepository.superintendent,
                          child: Text('Superintendent of Police (Rural)'),
                        ),
                      ],
                      onChanged: (v) => setSheetState(() {
                        unitType = v;
                        district = null;
                        station = null;
                      }),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (unitType != null)
                      SearchablePickerField(
                        label: 'District',
                        hintText: 'Select district',
                        leadingIcon: Icons.map_rounded,
                        value: district,
                        items: districts,
                        onChanged: (v) => setSheetState(() {
                          district = v;
                          station = null;
                        }),
                      ),
                    if (district != null && stations.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      SearchablePickerField(
                        label: 'Police station',
                        hintText: 'Select station',
                        leadingIcon: Icons.local_police_rounded,
                        value: station,
                        items: stations,
                        onChanged: (v) => setSheetState(() => station = v),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _assigning ||
                                unitType == null ||
                                district == null ||
                                station == null
                            ? null
                            : () async {
                                Navigator.pop(ctx);
                                setState(() => _assigning = true);
                                try {
                                  await _firestore.assignFloatingUserToStation(
                                    uid: user.uid,
                                    stationName: station!,
                                    district: district!,
                                    stationAddress:
                                        '$district, $state • $unitType',
                                  );
                                  if (!mounted) return;
                                  _snack(
                                    '${user.name} assigned to $station.',
                                    AppColors.successGreen,
                                  );
                                  setState(() {
                                    _result = null;
                                    _searchCtrl.clear();
                                  });
                                } catch (e) {
                                  if (!mounted) return;
                                  _snack(
                                    'Assignment failed. Check permissions.',
                                    AppColors.dangerRed,
                                  );
                                } finally {
                                  if (mounted) {
                                    setState(() => _assigning = false);
                                  }
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.navyMid,
                          foregroundColor: Colors.white,
                        ),
                        child: Text(
                          'Confirm assignment',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _onAssign(UserModel user, AuthProvider auth) async {
    if (_isPi(auth) && !_isSenior(auth)) {
      await _assignPiInstant(user, auth);
    } else if (_isSenior(auth)) {
      await _showSeniorAssignSheet(user);
    } else {
      _snack(
        'You do not have permission to assign officers.',
        AppColors.dangerRed,
      );
    }
  }

  String _selectedRankFilter = 'All';

  static final List<UserModel> _dummyAvailableOfficers = [];

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canAssign = TransferRequestRoles.canAssignOfficers(auth.designation);

    final filteredList = _dummyAvailableOfficers.where((u) {
      if (_selectedRankFilter == 'All') return true;
      if (_selectedRankFilter == 'Officers (API/PSI)') {
        return u.designation == 'API' || u.designation == 'PSI';
      }
      if (_selectedRankFilter == 'Constabulary') {
        return u.designation == 'ASI' ||
            u.designation == 'HC' ||
            u.designation == 'PC';
      }
      return true;
    }).toList();

    return ModernPageShell(
      title: 'Assign Officer',
      heroTitle: 'Officer Posting & Station Assignment',
      heroSubtitle:
          'Search unassigned officers by mobile or email and assign them to a station',
      heroIcon: Icons.person_add_alt_1_rounded,
      heroTrailing: canAssign
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.28),
                ),
              ),
              child: Text(
                '${filteredList.length} Available',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            )
          : null,
      child: !canAssign
          ? _buildCardShell(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: AppColors.navyMid.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.lock_outline_rounded,
                        color: AppColors.navyMid,
                        size: 26,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Only PI/API or senior officers (SP/CP) can assign unassigned officers.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        color: AppColors.lightText,
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSearchCard(),
                const SizedBox(height: 16),
                _result != null
                    ? _buildResultPanel(auth)
                    : _buildRosterCard(filteredList, auth),
              ],
            ),
    );
  }

  Widget _buildCardShell({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildSearchCard() {
    return _buildCardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.navyMid.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.person_search_rounded,
                  color: AppColors.navyMid,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Find Unassigned Officer',
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navyDark,
                      ),
                    ),
                    Text(
                      'Search by exact 10-digit mobile or email.',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppColors.lightSubText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 560;
              final field = TextField(
                controller: _searchCtrl,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.search,
                style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  color: AppColors.navyDark,
                ),
                decoration: InputDecoration(
                  hintText: 'Mobile (10 digits) or email',
                  hintStyle: GoogleFonts.poppins(
                    fontSize: 13,
                    color: AppColors.lightSubText,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.navyMid,
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppColors.navyMid,
                      width: 1.5,
                    ),
                  ),
                  suffixIcon: _searching
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : null,
                ),
                onSubmitted: (_) => _search(),
              );

              final searchButton = SizedBox(
                height: 48,
                child: FilledButton.icon(
                  onPressed: _searching ? null : _search,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.navyMid,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: Text(
                    _searching ? 'Searching...' : 'Search Officer',
                    style: GoogleFonts.poppins(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );

              if (isWide) {
                return Row(
                  children: [
                    Expanded(child: field),
                    const SizedBox(width: 12),
                    searchButton,
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  field,
                  const SizedBox(height: 10),
                  searchButton,
                ],
              );
            },
          ),
          if (_searchError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.warningOrange.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.warningOrange.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppColors.warningOrange,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _searchError!,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        color: AppColors.navyDark,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResultPanel(AuthProvider auth) {
    return _buildCardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.successGreen.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.how_to_reg_rounded,
                  size: 19,
                  color: AppColors.successGreen,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Matched Officer',
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() {
                  _result = null;
                  _searchError = null;
                }),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: Text(
                  'Clear',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _UserResultCard(
            user: _result!,
            assigning: _assigning,
            onAssign: () => _onAssign(_result!, auth),
          ),
        ],
      ),
    );
  }

  Widget _buildRosterCard(List<UserModel> filteredList, AuthProvider auth) {
    return _buildCardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.navyMid.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.badge_rounded,
                  size: 19,
                  color: AppColors.navyDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Available Officers for Posting',
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.successGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${filteredList.length} Available',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.successGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
                ['All', 'Officers (API/PSI)', 'Constabulary'].map((filter) {
              final isSelected = _selectedRankFilter == filter;
              return ChoiceChip(
                label: Text(
                  filter,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: isSelected ? Colors.white : AppColors.navyDark,
                  ),
                ),
                selected: isSelected,
                selectedColor: AppColors.navyMid,
                backgroundColor: const Color(0xFFF8FAFC),
                checkmarkColor: Colors.white,
                side: BorderSide(
                  color:
                      isSelected ? AppColors.navyMid : const Color(0xFFE2E8F0),
                ),
                onSelected: (_) {
                  setState(() => _selectedRankFilter = filter);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          if (filteredList.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.navyMid.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.people_outline_rounded,
                      size: 24,
                      color: AppColors.navyMid,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No Unassigned Officers',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navyDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'No unassigned officers currently awaiting posting.\nUse the search panel to find by mobile or email.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      color: AppColors.lightSubText,
                      fontSize: 12.5,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            )
          else
            ...filteredList.map((officer) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _UserResultCard(
                  user: officer,
                  assigning: _assigning,
                  onAssign: () => _onAssign(officer, auth),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _UserResultCard extends StatelessWidget {
  const _UserResultCard({
    required this.user,
    required this.assigning,
    required this.onAssign,
  });

  final UserModel user;
  final bool assigning;
  final VoidCallback onAssign;

  @override
  Widget build(BuildContext context) {
    final photo = user.photoUrl.trim();

    final infoColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          user.name,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: 15,
            color: AppColors.navyDark,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          user.designation,
          style: GoogleFonts.poppins(
            fontSize: 12,
            color: AppColors.navyMid,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Station: Unassigned',
          style: GoogleFonts.poppins(
            fontSize: 11.5,
            color: AppColors.lightSubText,
          ),
        ),
        Text(
          user.phone.isNotEmpty ? user.phone : user.email,
          style: GoogleFonts.poppins(
            fontSize: 11.5,
            color: AppColors.lightSubText,
          ),
        ),
      ],
    );

    final actionWidget = assigning
        ? const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : FilledButton(
            onPressed: onAssign,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.navyMid,
              minimumSize: const Size(0, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'Assign Station',
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 400;
          final avatar = CircleAvatar(
            radius: 26,
            backgroundColor: AppColors.navyMid.withValues(alpha: 0.12),
            backgroundImage: photo.isNotEmpty ? NetworkImage(photo) : null,
            child: photo.isEmpty
                ? Text(
                    user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w700,
                      color: AppColors.navyMid,
                    ),
                  )
                : null,
          );

          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    avatar,
                    const SizedBox(width: 12),
                    Expanded(child: infoColumn),
                  ],
                ),
                const SizedBox(height: 12),
                actionWidget,
              ],
            );
          }

          return Row(
            children: [
              avatar,
              const SizedBox(width: 12),
              Expanded(child: infoColumn),
              const SizedBox(width: 12),
              actionWidget,
            ],
          );
        },
      ),
    );
  }
}
