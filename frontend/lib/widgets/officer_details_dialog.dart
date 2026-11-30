// lib/widgets/officer_details_dialog.dart
// Executive Officer Registration Form Details Dialog with Smart N/A and Not Submitted tags.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';

class OfficerDetailsDialog extends StatelessWidget {
  final Map<String, dynamic> officerData;
  final Function(String uid, String name)? onApprove;
  final Function(String uid, String name)? onReject;
  final bool isBusy;

  const OfficerDetailsDialog({
    super.key,
    required this.officerData,
    this.onApprove,
    this.onReject,
    this.isBusy = false,
  });

  static void show(
    BuildContext context, {
    required Map<String, dynamic> officerData,
    Function(String uid, String name)? onApprove,
    Function(String uid, String name)? onReject,
    bool isBusy = false,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => OfficerDetailsDialog(
        officerData: officerData,
        onApprove: onApprove,
        onReject: onReject,
        isBusy: isBusy,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = officerData['registration_uid']?.toString() ??
        officerData['uid']?.toString() ??
        '';
    final name = officerData['name']?.toString() ??
        officerData['title']?.toString() ??
        'Officer';
    final desig = officerData['designation']?.toString() ?? '';
    final email = officerData['email']?.toString() ?? '';
    final phone = officerData['phone']?.toString() ?? '';
    final badge = officerData['badge_number']?.toString() ??
        officerData['govt_id']?.toString() ??
        '';
    final roleId = officerData['role_id']?.toString() ?? '';
    final station = officerData['target_station']?.toString() ??
        officerData['station_name']?.toString() ??
        '';
    final district = officerData['target_district']?.toString() ??
        officerData['district']?.toString() ??
        '';
    final divName = officerData['division_name']?.toString() ?? '';
    final photoUrl = officerData['photo_url']?.toString() ?? '';
    final idCardUrl = officerData['id_card_url']?.toString() ?? '';

    // Approve/Reject buttons mean a registration review; otherwise it is an
    // officer's profile opened from a hierarchy screen.
    final isReview = onApprove != null || onReject != null;
    final accountStatus =
        officerData['account_status']?.toString() ?? 'pending_approval';
    final isActive = accountStatus == 'active';
    final statusLabel = isActive
        ? 'ACTIVE'
        : accountStatus.startsWith('pending')
            ? 'PENDING APPROVAL'
            : accountStatus.replaceAll('_', ' ').toUpperCase();
    final Color statusColor = isActive
        ? const Color(0xFF15803D)
        : accountStatus.startsWith('pending')
            ? AppColors.navyMid
            : const Color(0xFFDC2626);
    final Color statusBg = isActive
        ? const Color(0xFFECFDF5)
        : accountStatus.startsWith('pending')
            ? const Color(0xFFEEF2FF)
            : const Color(0xFFFEF2F2);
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
    final roleLabel = roleLabels[roleId] ?? roleId.replaceAll('_', ' ');

    final divisionStations = (officerData['additional_stations'] as List?)
            ?.map((s) => s.toString())
            .where((s) => s.trim().isNotEmpty)
            .toList() ??
        const <String>[];

    // Which units apply comes from the role, never from the rank text (a
    // City Admin with rank CP is not a State Admin).
    final isStateLevel = roleId.contains('state') ||
        roleId.contains('dgp') ||
        roleId.contains('master') ||
        roleId == 'super_admin' ||
        roleId == 'admin';
    final isDivLevel = roleId.contains('div') ||
        const {'district_admin', 'city_admin', 'sp', 'cp', 'dcp'}
            .contains(roleId);

    final maxDialogHeight = MediaQuery.of(context).size.height * 0.86;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 500,
          maxHeight: maxDialogHeight < 660 ? maxDialogHeight : 660,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── DIALOG HEADER ──
            Container(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(color: Color(0xFFE2E8F0)),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF2FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.badge_outlined,
                      color: AppColors.navyMid,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isReview
                              ? 'Officer Registration Details'
                              : 'Officer Details',
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navyDark,
                          ),
                        ),
                        Text(
                          isReview
                              ? 'Full registration submission review'
                              : 'Profile and assignment',
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: const Color(0xFF64748B),
                          ),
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
                        child: Icon(
                          Icons.close_rounded,
                          color: Color(0xFF64748B),
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── BODY CONTENT ──
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Profile Header Card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEEF2FF),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: photoUrl.isNotEmpty
                                ? Image.network(
                                    photoUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(
                                      Icons.person_rounded,
                                      size: 24,
                                      color: AppColors.navyMid,
                                    ),
                                  )
                                : const Icon(
                                    Icons.person_rounded,
                                    size: 24,
                                    color: AppColors.navyMid,
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name.isNotEmpty
                                      ? name
                                      : 'Officer Registration Request',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navyDark,
                                  ),
                                ),
                                if (desig.isNotEmpty)
                                  Text(
                                    desig,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFF64748B),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: statusColor.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: statusColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  statusLabel,
                                  style: GoogleFonts.poppins(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: statusColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    _sectionTitle('PERSONAL & CONTACT INFORMATION'),
                    const SizedBox(height: 8),
                    _sectionCard([
                      _detailRow('Full Name', name),
                      _detailRow('Government Email', email),
                      _detailRow('Phone Number', phone),
                      _detailRow('Role', roleLabel),
                      _detailRow('Rank / Designation', desig),
                      _detailRow('Badge No. / Govt ID', badge, isLast: true),
                    ]),

                    const SizedBox(height: 16),
                    _sectionTitle('JURISDICTION & ASSIGNMENT'),
                    const SizedBox(height: 8),
                    _sectionCard([
                      _detailRow('State Jurisdiction', 'Maharashtra (MH)'),
                      _detailRow(
                        'Police Division',
                        divName.isNotEmpty
                            ? divName
                            : (isStateLevel
                                ? 'Not Applicable (State Admin)'
                                : ''),
                      ),
                      _detailRow(
                        'District Range',
                        district.isNotEmpty
                            ? district
                            : (isStateLevel
                                ? 'Not Applicable (State Admin)'
                                : ''),
                      ),
                      _detailRow(
                        divisionStations.isNotEmpty
                            ? 'Division Stations'
                            : 'Police Station',
                        divisionStations.isNotEmpty
                            ? divisionStations.join(', ')
                            : station.isNotEmpty
                                ? station
                                : ((isStateLevel || isDivLevel)
                                    ? 'Not Applicable (High Rank / Command)'
                                    : ''),
                        isLast: true,
                      ),
                    ]),

                    const SizedBox(height: 16),
                    _sectionTitle('VERIFICATION DOCUMENTS'),
                    const SizedBox(height: 8),

                    Row(
                      children: [
                        Expanded(
                          child: _documentPreview(
                            label: 'Profile Photo',
                            url: photoUrl,
                            icon: Icons.portrait_rounded,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _documentPreview(
                            label: 'Official ID Card',
                            url: idCardUrl,
                            icon: Icons.badge_outlined,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // ── FOOTER ACTION BUTTONS ──
            if (onApprove != null || onReject != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Row(
                  children: [
                    if (onReject != null)
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: OutlinedButton.icon(
                            onPressed: isBusy
                                ? null
                                : () {
                                    Navigator.pop(context);
                                    onReject!(uid, name);
                                  },
                            icon: const Icon(Icons.close_rounded, size: 16),
                            label: Text(
                              'Reject Request',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.dangerRed,
                              side: BorderSide(
                                color: AppColors.dangerRed.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (onReject != null && onApprove != null)
                      const SizedBox(width: 12),
                    if (onApprove != null)
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: FilledButton.icon(
                            onPressed: isBusy
                                ? null
                                : () {
                                    Navigator.pop(context);
                                    onApprove!(uid, name);
                                  },
                            icon: isBusy
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.check_rounded, size: 16),
                            label: Text(
                              'Approve Officer',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.successGreen,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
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
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: GoogleFonts.poppins(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF64748B),
        letterSpacing: 0.7,
      ),
    );
  }

  Widget _sectionCard(List<Widget> rows) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(children: rows),
    );
  }

  Widget _detailRow(String label, String value, {bool isLast = false}) {
    final isEmpty = value.trim().isEmpty;
    final isNotApplicable = value.contains('Not Applicable');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: const Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: isNotApplicable || isEmpty
                ? Text(
                    isNotApplicable ? 'Not Applicable' : 'Not Submitted',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF94A3B8),
                    ),
                  )
                : Text(
                    value,
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navyDark,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _documentPreview({
    required String label,
    required String url,
    required IconData icon,
  }) {
    final hasUrl = url.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 11,
            color: Colors.grey.shade700,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          height: 84,
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          clipBehavior: Clip.antiAlias,
          child: hasUrl
              ? Image.network(
                  url,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  errorBuilder: (_, __, ___) =>
                      _noDocWidget('Image Load Error'),
                )
              : _noDocWidget('Not Submitted'),
        ),
      ],
    );
  }

  Widget _noDocWidget(String text) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.insert_drive_file_outlined,
            size: 20,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 2),
          Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 10,
              color: Colors.grey.shade500,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}
