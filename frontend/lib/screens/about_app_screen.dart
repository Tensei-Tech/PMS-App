// lib/screens/about_app_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../services/app_version.dart';
import '../utils/company_contact.dart';

class AboutAppScreen extends StatelessWidget {
  const AboutAppScreen({super.key});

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
                    'Opening ${label ?? 'Link'} ($copyText copied to clipboard)',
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
    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 600;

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
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: isWide ? 24 : 10,
            vertical: isWide ? 18 : 10,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: isWide ? 820 : 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildIdentityBanner(isWide: isWide),
                  SizedBox(height: isWide ? 14 : 10),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.navyDark.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    padding: EdgeInsets.all(isWide ? 16 : 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildSectionHeading(
                            'App Overview', Icons.info_outline_rounded),
                        SizedBox(height: isWide ? 8 : 6),
                        _buildOverviewRows(context, isWide: isWide),
                        SizedBox(height: isWide ? 14 : 10),
                        _buildSectionHeading(
                            "What's Inside", Icons.auto_awesome_rounded),
                        SizedBox(height: isWide ? 8 : 6),
                        _buildFeaturesGrid(isWide: isWide),
                        SizedBox(height: isWide ? 14 : 10),
                        const Divider(height: 1, color: Color(0xFFE2E8F0)),
                        SizedBox(height: isWide ? 12 : 10),
                        _buildBottomBar(context, isWide: isWide),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIdentityBanner({required bool isWide}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 18 : 12,
        vertical: isWide ? 12 : 10,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.navyDark, AppColors.navyMid],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.14),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: isWide ? 38 : 32,
            height: isWide ? 38 : 32,
            decoration: BoxDecoration(
              color: AppColors.goldPrimary.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.goldPrimary.withValues(alpha: 0.45),
              ),
            ),
            child: Icon(
              Icons.shield_outlined,
              color: AppColors.goldLight,
              size: isWide ? 20 : 17,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PMS — Police Management System',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: isWide ? 14.5 : 12.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                Text(
                  'Built for those who serve.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: isWide ? 11.5 : 10.5,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            constraints: BoxConstraints(maxWidth: isWide ? 220 : 120),
            padding: EdgeInsets.symmetric(
              horizontal: isWide ? 10 : 8,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: AppColors.goldPrimary.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppColors.goldPrimary.withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              AppVersion.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: isWide ? 11 : 9.5,
                fontWeight: FontWeight.w600,
                color: AppColors.goldLight,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeading(String title, IconData icon) {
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
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.navyDark,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOverviewRows(BuildContext context, {required bool isWide}) {
    final items = [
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
      (
        icon: Icons.phone_android_rounded,
        label: 'Platform',
        value: 'Flutter • Android, iOS & Web',
        color: AppColors.successGreen,
        onTap: () {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Running on Cross-Platform PMS Engine',
                style: GoogleFonts.poppins(color: Colors.white, fontSize: 12.5),
              ),
              backgroundColor: AppColors.navyMid,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              margin: const EdgeInsets.all(AppSpacing.md),
            ),
          );
        },
      ),
    ];

    if (isWide) {
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisExtent: 52,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          return _buildCompactInfoTile(
            icon: item.icon,
            label: item.label,
            value: item.value,
            color: item.color,
            onTap: item.onTap,
          );
        },
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: Color(0xFFE2E8F0)),
            InkWell(
              onTap: items[i].onTap,
              borderRadius: BorderRadius.vertical(
                top: i == 0 ? const Radius.circular(10) : Radius.zero,
                bottom: i == items.length - 1
                    ? const Radius.circular(10)
                    : Radius.zero,
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: Row(
                  children: [
                    Icon(items[i].icon, size: 15, color: items[i].color),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 64,
                      child: Text(
                        items[i].label,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        items[i].value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navyDark,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: AppColors.lightSubText,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompactInfoTile({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 16),
              ),
              const SizedBox(width: 9),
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
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: AppColors.lightSubText,
                      ),
                    ),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navyDark,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 11,
                color: AppColors.lightSubText,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeaturesGrid({required bool isWide}) {
    final features = [
      (Icons.lock_rounded, 'Secure Login', AppColors.infoBlue),
      (Icons.assignment_rounded, 'Duty Records', AppColors.successGreen),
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
        mainAxisExtent: isWide ? 38 : 30,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemCount: features.length,
      itemBuilder: (context, index) {
        final f = features[index];
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: f.$3.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(f.$1, size: 13, color: f.$3),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  f.$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: isWide ? 11.5 : 11,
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

  Widget _buildBottomBar(BuildContext context, {required bool isWide}) {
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
      runSpacing: 6,
      alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
      children: socials.map((s) {
        return InkWell(
          onTap: () => _launchUrl(context, s.$2, copyText: s.$2, label: s.$3),
          borderRadius: BorderRadius.circular(AppRadius.full),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: s.$4.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppRadius.full),
              border: Border.all(color: s.$4.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(s.$1, size: 13, color: s.$4),
                const SizedBox(width: 5),
                Text(
                  s.$3,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: s.$4,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );

    final copyright = Text(
      'Made with ❤️ by Tensei Tech • © 2026 PMS',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: isWide ? TextAlign.right : TextAlign.center,
      style: GoogleFonts.poppins(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: AppColors.lightSubText,
      ),
    );

    if (isWide) {
      return Row(
        children: [
          socialWrap,
          const SizedBox(width: 12),
          Expanded(child: copyright),
        ],
      );
    }

    return Column(
      children: [
        socialWrap,
        const SizedBox(height: 8),
        copyright,
      ],
    );
  }
}
