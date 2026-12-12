// lib/screens/about_app_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_version.dart';
import '../theme/app_theme.dart';
import '../utils/company_contact.dart';
import '../widgets/keyboard_grid_navigator.dart';

class AboutAppScreen extends StatefulWidget {
  const AboutAppScreen({super.key});

  @override
  State<AboutAppScreen> createState() => _AboutAppScreenState();
}

class _AboutAppScreenState extends State<AboutAppScreen> {
  final GridKeyboardController _contactKeyboard = GridKeyboardController();

  @override
  void dispose() {
    _contactKeyboard.dispose();
    super.dispose();
  }

  Future<void> _launchUrl(
    BuildContext context,
    String url, {
    String? copyText,
    String? label,
  }) async {
    if (copyText != null) {
      await Clipboard.setData(ClipboardData(text: copyText));
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Opening ${label ?? 'Link'} ($copyText copied)',
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.navyDark,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            margin: const EdgeInsets.all(AppSpacing.md),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }

    try {
      final Uri uri = Uri.parse(url);
      bool launched = false;
      try {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}

      if (!launched) {
        try {
          launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
        } catch (_) {}
      }

      if (!launched) {
        try {
          await launchUrl(uri);
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[AboutApp] Launch error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 640;

    final contacts = [
      (
        icon: Icons.business_rounded,
        label: 'Developer',
        value: CompanyContact.name,
        color: AppColors.navyMid,
        onTap: () => _launchUrl(
              context,
              CompanyContact.websiteUrl,
              copyText: CompanyContact.name,
              label: 'Developer',
            ),
      ),
      (
        icon: Icons.alternate_email_rounded,
        label: 'Email',
        value: CompanyContact.email,
        color: AppColors.infoBlue,
        onTap: () => _launchUrl(
              context,
              CompanyContact.emailUri(subject: 'PMS Inquiry'),
              copyText: CompanyContact.email,
              label: 'Email',
            ),
      ),
      (
        icon: Icons.call_rounded,
        label: 'Phone',
        value: CompanyContact.phoneDisplay,
        color: AppColors.successGreen,
        onTap: () => _launchUrl(
              context,
              CompanyContact.phoneUri,
              copyText: CompanyContact.phoneDisplay,
              label: 'Phone',
            ),
      ),
      (
        icon: Icons.language_rounded,
        label: 'Website',
        value: CompanyContact.website,
        color: AppColors.goldPrimary,
        onTap: () => _launchUrl(
              context,
              CompanyContact.websiteUrl,
              copyText: CompanyContact.websiteUrl,
              label: 'Website',
            ),
      ),
    ];

    _contactKeyboard.updateMetrics(
      itemCount: contacts.length,
      crossAxisCount: isWide ? 2 : 1,
    );

    return Focus(
      autofocus: true,
      skipTraversal: true,
      onKeyEvent: (_, event) => _contactKeyboard.handleKeyEvent(
        event,
        allowEntryFromOutside: true,
        onActivate: (i) {
          if (i >= 0 && i < contacts.length) contacts[i].onTap();
        },
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F6FA),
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
            'About PMS',
            style: GoogleFonts.poppins(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: AppColors.navyDark,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: const Color(0xFFE2E8F0)),
          ),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compactH = !isWide && constraints.maxHeight < 660;
              final hPad = isWide ? 24.0 : 14.0;
              final vPad = isWide ? 20.0 : (compactH ? 6.0 : 14.0);
              final gap = isWide ? 16.0 : (compactH ? 6.0 : 12.0);
              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - vPad * 2)
                        .clamp(0, double.infinity),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 880,
                        minHeight: (constraints.maxHeight - vPad * 2)
                            .clamp(0, double.infinity),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildIdentityBanner(
                                  isWide: isWide, compact: compactH),
                              SizedBox(height: gap),
                              _buildSectionCard(
                                title: 'Developer & Support',
                                icon: Icons.info_outline_rounded,
                                isWide: isWide,
                                compact: compactH,
                                child: _buildContactSection(contacts,
                                    isWide: isWide, compact: compactH),
                              ),
                              SizedBox(height: gap),
                              _buildSectionCard(
                                title: "What's Inside",
                                icon: Icons.auto_awesome_rounded,
                                isWide: isWide,
                                compact: compactH,
                                child: _buildFeaturesGrid(
                                    isWide: isWide, compact: compactH),
                              ),
                            ],
                          ),
                          Padding(
                            padding: EdgeInsets.only(
                                top: isWide ? 24 : (compactH ? 6 : 12)),
                            child: _buildBottomBar(context,
                                isWide: isWide, compact: compactH),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildIdentityBanner({required bool isWide, bool compact = false}) {
    final badge = Container(
      width: isWide ? 48 : (compact ? 34 : 42),
      height: isWide ? 48 : (compact ? 34 : 42),
      decoration: BoxDecoration(
        color: AppColors.goldPrimary.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppColors.goldPrimary.withValues(alpha: 0.45),
        ),
      ),
      child: Icon(
        Icons.shield_outlined,
        color: AppColors.goldLight,
        size: isWide ? 24 : 21,
      ),
    );

    final chips = isWide
        ? Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _heroChip(
                icon: Icons.verified_outlined,
                label: AppVersion.label,
                gold: true,
              ),
              _heroChip(
                icon: Icons.devices_rounded,
                label: 'Android · iOS · Web',
                gold: false,
              ),
            ],
          )
        : FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _heroChip(
                  icon: Icons.verified_outlined,
                  label: AppVersion.label,
                  gold: true,
                ),
                const SizedBox(width: 6),
                _heroChip(
                  icon: Icons.devices_rounded,
                  label: 'Android · iOS · Web',
                  gold: false,
                ),
              ],
            ),
          );

    return Container(
      padding: EdgeInsets.all(isWide ? 22 : 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.navyDark, AppColors.navyMid],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.goldPrimary.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.16),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: isWide
          ? Row(
              children: [
                badge,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PMS — Police Management System',
                        style: GoogleFonts.poppins(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Built for those who serve.',
                        style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          color: Colors.white.withValues(alpha: 0.82),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                chips,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    badge,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PMS — Police Management System',
                            style: GoogleFonts.poppins(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Built for those who serve.',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.82),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 6 : 10),
                chips,
              ],
            ),
    );
  }

  Widget _heroChip({
    required IconData icon,
    required String label,
    required bool gold,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: gold
            ? AppColors.goldPrimary.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: gold
              ? AppColors.goldPrimary.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.22),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: gold
                ? AppColors.goldLight
                : Colors.white.withValues(alpha: 0.9),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: gold ? AppColors.goldLight : Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required bool isWide,
    required Widget child,
    bool compact = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: EdgeInsets.all(isWide ? 18 : (compact ? 10 : 14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: AppColors.navyMid),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: isWide ? 13 : (compact ? 12 : 13),
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: isWide ? 12 : (compact ? 6 : 10)),
          child,
        ],
      ),
    );
  }

  Widget _buildContactSection(
    List<
            ({
              IconData icon,
              String label,
              String value,
              Color color,
              VoidCallback onTap,
            })>
        items, {
    required bool isWide,
    bool compact = false,
  }) {
    if (isWide) {
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisExtent: 62,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          return _buildContactTile(
            icon: item.icon,
            label: item.label,
            value: item.value,
            color: item.color,
            focusNode: _contactKeyboard.focusNodeFor(index),
            onTap: item.onTap,
          );
        },
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: Color(0xFFE2E8F0)),
            _buildPhoneContactRow(
              item: items[i],
              focusNode: _contactKeyboard.focusNodeFor(i),
              isFirst: i == 0,
              isLast: i == items.length - 1,
              compact: compact,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPhoneContactRow({
    required ({
      IconData icon,
      String label,
      String value,
      Color color,
      VoidCallback onTap,
    }) item,
    required FocusNode focusNode,
    required bool isFirst,
    required bool isLast,
    bool compact = false,
  }) {
    return ListenableBuilder(
      listenable: focusNode,
      builder: (_, __) => Container(
        decoration: focusNode.hasFocus
            ? BoxDecoration(
                borderRadius: BorderRadius.vertical(
                  top: isFirst ? const Radius.circular(12) : Radius.zero,
                  bottom: isLast ? const Radius.circular(12) : Radius.zero,
                ),
                border: Border.all(color: AppColors.navyMid, width: 1.5),
              )
            : null,
        child: InkWell(
          focusNode: focusNode,
          onTap: item.onTap,
          borderRadius: BorderRadius.vertical(
            top: isFirst ? const Radius.circular(12) : Radius.zero,
            bottom: isLast ? const Radius.circular(12) : Radius.zero,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: compact ? 5 : 9,
            ),
            child: Row(
              children: [
                if (compact)
                  Icon(item.icon, size: 14, color: item.color)
                else
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: item.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(item.icon, size: 14, color: item.color),
                  ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 72,
                  child: Text(
                    item.label,
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.lightSubText,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    item.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navyDark,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.open_in_new_rounded,
                  size: 14,
                  color: AppColors.lightSubText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContactTile({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required FocusNode focusNode,
    required VoidCallback onTap,
  }) {
    return ListenableBuilder(
      listenable: focusNode,
      builder: (_, __) {
        final focused = focusNode.hasFocus;
        return Material(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            focusNode: focusNode,
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            hoverColor: AppColors.navyMid.withValues(alpha: 0.04),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: focused ? AppColors.navyMid : const Color(0xFFE2E8F0),
                  width: focused ? 1.5 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icon, color: color, size: 18),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.lightSubText,
                          ),
                        ),
                        Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navyDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.open_in_new_rounded,
                    size: 14,
                    color: AppColors.lightSubText,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFeaturesGrid({required bool isWide, bool compact = false}) {
    final features = [
      (Icons.lock_rounded, 'Secure Login', AppColors.infoBlue),
      (Icons.assignment_rounded, 'Monthly Records', AppColors.successGreen),
      (Icons.dashboard_rounded, 'Smart Dashboard', AppColors.goldPrimary),
      (
        Icons.notifications_active_rounded,
        'Live Alerts',
        AppColors.warningOrange,
      ),
      (Icons.translate_rounded, 'Multi-Language', AppColors.navyMid),
      (Icons.groups_rounded, 'Staff Management', AppColors.navyDark),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: isWide ? 3 : 2,
        mainAxisExtent: isWide ? 46 : (compact ? 28 : 36),
        crossAxisSpacing: isWide ? 8 : 6,
        mainAxisSpacing: isWide ? 8 : (compact ? 4 : 6),
      ),
      itemCount: features.length,
      itemBuilder: (context, index) {
        final f = features[index];
        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(isWide ? 10 : 8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Container(
                width: isWide ? 26 : 22,
                height: isWide ? 26 : 22,
                decoration: BoxDecoration(
                  color: f.$3.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(f.$1, size: isWide ? 14 : 12, color: f.$3),
              ),
              SizedBox(width: isWide ? 8 : 6),
              Expanded(
                child: Text(
                  f.$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: isWide ? 12 : 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navyDark,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBottomBar(BuildContext context,
      {required bool isWide, bool compact = false}) {
    final socials = [
      (
        Icons.link_rounded,
        'https://www.linkedin.com/company/tensei-tech-pvt-ltd/',
        'LinkedIn',
        AppColors.infoBlue,
      ),
      (
        Icons.camera_alt_rounded,
        'https://www.instagram.com/tenseitechpvtltd',
        'Instagram',
        const Color(0xFFE1306C),
      ),
      (
        Icons.language_rounded,
        'https://tenseitech.com/',
        'Website',
        AppColors.goldPrimary,
      ),
    ];

    final socialWrap = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
      children: socials.map((s) {
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.full),
          child: InkWell(
            onTap: () => _launchUrl(context, s.$2, copyText: s.$2, label: s.$3),
            borderRadius: BorderRadius.circular(AppRadius.full),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: isWide ? 12 : 10,
                vertical: isWide ? 7 : (compact ? 3 : 5),
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.full),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(s.$1, size: 14, color: s.$4),
                  const SizedBox(width: 6),
                  Text(
                    s.$3,
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navyDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );

    final copyright = Text(
      'Made with ❤️ by Tensei Tech • © 2026 PMS',
      maxLines: isWide ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      textAlign: isWide ? TextAlign.right : TextAlign.center,
      style: GoogleFonts.poppins(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: AppColors.lightSubText,
      ),
    );

    if (isWide) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            socialWrap,
            const SizedBox(width: 12),
            Expanded(child: copyright),
          ],
        ),
      );
    }

    return Column(
      children: [
        socialWrap,
        SizedBox(height: compact ? 4 : 6),
        copyright,
      ],
    );
  }
}
