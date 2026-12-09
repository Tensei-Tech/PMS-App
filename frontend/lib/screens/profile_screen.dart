import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';
import '../utils/app_constants.dart';
import 'profile_edit_screen.dart';
import 'transfer_request_screen.dart';
import 'pending_transfers_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isWide = MediaQuery.of(context).size.width >= 800;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.navyDark,
            size: 19,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Text(
          'My Profile',
          style: GoogleFonts.poppins(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.navyDark,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE2E8F0)),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: isWide
                  ? OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        AppTheme.fadeSlideRoute(
                          page: const ProfileEditScreen(),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.navyDark,
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                        backgroundColor: const Color(0xFFF8FAFC),
                        minimumSize: const Size(0, 38),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: Text(
                        'Edit Profile',
                        style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  : IconButton(
                      onPressed: () => Navigator.push(
                        context,
                        AppTheme.fadeSlideRoute(
                          page: const ProfileEditScreen(),
                        ),
                      ),
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: AppColors.navyMid,
                        size: 21,
                      ),
                      tooltip: 'Edit Profile',
                    ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.symmetric(
          horizontal: isWide ? 24 : 14,
          vertical: isWide ? 22 : 14,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: LayoutBuilder(builder: (context, constraints) {
              // Personal and Office cards side by side when there is room.
              final twoCol = constraints.maxWidth >= 760;
              final personal = _buildPersonalInformationSection(auth);
              final office = _buildStationInformationSection(auth);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeroHeader(context, auth, isWide: isWide),
                  const SizedBox(height: 16),
                  if (twoCol)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 3, child: personal),
                          const SizedBox(width: 16),
                          Expanded(flex: 2, child: office),
                        ],
                      ),
                    )
                  else ...[
                    personal,
                    const SizedBox(height: 14),
                    office,
                  ],
                  if (_hasActions(auth)) ...[
                    SizedBox(height: twoCol ? 16 : 14),
                    _buildActionsSection(context, auth, twoCol: twoCol),
                  ],
                  const SizedBox(height: 16),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  bool _hasActions(AuthProvider auth) {
    return TransferRequestRoles.canSubmitTransferRequest(auth.designation) ||
        TransferRequestRoles.canApproveTransfers(auth.designation);
  }

  Widget _buildHeroHeader(
    BuildContext context,
    AuthProvider auth, {
    required bool isWide,
  }) {
    final name = auth.displayName;
    final desig = auth.designation.isNotEmpty ? auth.designation : 'Officer';
    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    final size = isWide ? 76.0 : 60.0;

    final avatar = Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.goldPrimary.withValues(alpha: 0.7),
          width: 2,
        ),
      ),
      child: ClipOval(
        child: auth.profilePhoto.isNotEmpty
            ? Image.network(
                auth.profilePhoto,
                fit: BoxFit.cover,
                errorBuilder: (ctx, err, stack) =>
                    _buildAvatarInitial(initials, isWide),
              )
            : _buildAvatarInitial(initials, isWide),
      ),
    );

    Widget chip(IconData icon, String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppRadius.full),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 13, color: AppColors.goldLight),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ]),
        );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.navyDark, AppColors.navyMid],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.16),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(children: [
        // Soft decorative circles.
        Positioned(
          right: -40,
          top: -60,
          child: Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.05),
            ),
          ),
        ),
        Positioned(
          right: 90,
          bottom: -70,
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.04),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isWide ? 24 : 16,
            vertical: isWide ? 22 : 16,
          ),
          child: Row(children: [
            avatar,
            SizedBox(width: isWide ? 18 : 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: isWide ? 20 : 16.5,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    chip(Icons.military_tech_rounded, desig.toUpperCase()),
                    if (auth.stationName.isNotEmpty)
                      chip(Icons.location_on_rounded, auth.stationName),
                  ]),
                ],
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _buildAvatarInitial(String initials, bool isWide) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navyAccent, AppColors.navyLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          initials.isEmpty ? 'O' : initials,
          style: GoogleFonts.poppins(
            fontSize: isWide ? 24 : 20,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _buildPersonalInformationSection(AuthProvider auth) {
    final username = auth.username.isNotEmpty
        ? auth.username
        : (auth.email.contains('@') ? auth.email.split('@')[0] : auth.fullName);
    return _buildSectionCard(
      title: 'Personal Information',
      icon: Icons.person_rounded,
      children: [
        _buildTileItem(
          icon: Icons.person_outline_rounded,
          label: 'Full name',
          value: auth.fullName,
        ),
        _buildTileItem(
          icon: Icons.military_tech_outlined,
          label: 'Designation',
          value: auth.designation,
        ),
        _buildTileItem(
          icon: Icons.phone_android_rounded,
          label: 'Phone no.',
          value: auth.phone,
        ),
        _buildTileItem(
          icon: Icons.mail_outline_rounded,
          label: 'Gov email',
          value: auth.email,
        ),
        _buildTileItem(
          icon: Icons.account_circle_outlined,
          label: 'Username',
          value: username,
        ),
      ],
    );
  }

  Widget _buildStationInformationSection(AuthProvider auth) {
    return _buildSectionCard(
      title: 'Office Information',
      icon: Icons.business_rounded,
      children: [
        _buildTileItem(
          icon: Icons.business_outlined,
          label: 'Office name',
          value: auth.stationName,
        ),
        _buildTileItem(
          icon: Icons.location_on_outlined,
          label: 'Address',
          value: auth.stationAddress,
          maxLines: 3,
        ),
        _buildTileItem(
          icon: Icons.phone_in_talk_outlined,
          label: 'Landline',
          value: auth.stationLandline,
        ),
      ],
    );
  }

  Widget _buildActionsSection(
    BuildContext context,
    AuthProvider auth, {
    required bool twoCol,
  }) {
    final actions = <Widget>[
      if (TransferRequestRoles.canSubmitTransferRequest(auth.designation))
        _buildActionTile(
          context,
          title: 'Request Transfer',
          subtitle: 'Submit transfer request to senior authority',
          icon: Icons.swap_horiz_rounded,
          iconColor: AppColors.cyanDark,
          onTap: () => Navigator.push(
            context,
            AppTheme.fadeSlideRoute(page: const TransferRequestScreen()),
          ),
        ),
      if (TransferRequestRoles.canApproveTransfers(auth.designation))
        _buildActionTile(
          context,
          title: SeniorOfficerRoles.canSwitchLocation(auth.designation)
              ? 'Pending PI Transfers'
              : 'Pending Transfers',
          subtitle: 'Review and approve subordinate transfers',
          icon: Icons.pending_actions_rounded,
          iconColor: Colors.orange.shade800,
          onTap: () => Navigator.push(
            context,
            AppTheme.fadeSlideRoute(page: const PendingTransfersScreen()),
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10),
          child: Text(
            'OFFICER ACTIONS',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.lightSubText,
              letterSpacing: 0.8,
            ),
          ),
        ),
        if (twoCol && actions.length > 1)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 16),
                  Expanded(child: actions[i]),
                ],
              ],
            ),
          )
        else
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            actions[i],
          ],
      ],
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Row(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.navyMid.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: AppColors.navyMid),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark,
                  ),
                ),
              ),
            ]),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFEEF2F6)),
          const SizedBox(height: 4),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.only(left: 64, right: 18),
                child:
                    Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
              ),
            children[i],
          ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildTileItem({
    required IconData icon,
    required String label,
    required String value,
    int maxLines = 1,
  }) {
    final missing = value.trim().isEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: AppColors.navyMid, size: 17),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.lightSubText,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  missing ? 'Not added' : value,
                  maxLines: maxLines,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 13.5,
                    height: 1.35,
                    fontWeight: missing ? FontWeight.w500 : FontWeight.w600,
                    color:
                        missing ? const Color(0xFF94A3B8) : AppColors.navyDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionTile(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cardDecoration(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          splashColor: iconColor.withValues(alpha: 0.08),
          child: Stack(children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 4, color: iconColor),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: iconColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: iconColor, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navyDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: AppColors.lightSubText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: iconColor.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.chevron_right_rounded,
                        size: 18, color: iconColor),
                  ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE2E8F0)),
      boxShadow: [
        BoxShadow(
          color: AppColors.navyDark.withValues(alpha: 0.05),
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }
}
