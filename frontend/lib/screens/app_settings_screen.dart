// lib/screens/app_settings_screen.dart

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../services/app_version.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/modern_page_shell.dart';

class AppSettingsScreen extends StatefulWidget {
  const AppSettingsScreen({super.key});

  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.watch<SettingsProvider>();

    final isWide = MediaQuery.of(context).size.width >= 760;

    return ModernPageShell(
      title: l10n.appSettings,
      heroTitle: 'App Configuration & Preferences',
      heroSubtitle:
          'Customize font sizing, system localization, and interface preferences',
      heroIcon: Icons.tune_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isWide)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SettingsSectionCard(
                      title: l10n.appTitle,
                      icon: Icons.text_fields_rounded,
                      accent: AppColors.navyMid,
                      children: [
                        SettingsListTile(
                          title: l10n.fontSize,
                          value: _fontSizeLabel(settings.fontSize),
                          icon: Icons.format_size_rounded,
                          onTap: () => _showFontSizePicker(context, settings),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: SettingsSectionCard(
                      title: l10n.appLanguage,
                      icon: Icons.language_rounded,
                      accent: AppColors.cyanDark,
                      children: [
                        SettingsListTile(
                          title: l10n.appLanguage,
                          value: settings.language,
                          icon: Icons.translate_rounded,
                          onTap: () => _showLanguagePicker(context, settings),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else ...[
            SettingsSectionCard(
              title: l10n.appTitle,
              icon: Icons.text_fields_rounded,
              accent: AppColors.navyMid,
              children: [
                SettingsListTile(
                  title: l10n.fontSize,
                  value: _fontSizeLabel(settings.fontSize),
                  icon: Icons.format_size_rounded,
                  onTap: () => _showFontSizePicker(context, settings),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SettingsSectionCard(
              title: l10n.appLanguage,
              icon: Icons.language_rounded,
              accent: AppColors.cyanDark,
              children: [
                SettingsListTile(
                  title: l10n.appLanguage,
                  value: settings.language,
                  icon: Icons.translate_rounded,
                  onTap: () => _showLanguagePicker(context, settings),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          _buildSystemInfoCard(),
        ],
      ),
    );
  }

  Widget _buildSystemInfoCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.navyMid.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.navyMid.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.info_outline_rounded,
              color: AppColors.navyMid,
              size: 20,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Police Management System (PMS)',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navyDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  AppVersion.label,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: AppColors.lightSubText,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.successGreen.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppRadius.full),
              border: Border.all(
                color: AppColors.successGreen.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.successGreen,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  'Online',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.successGreen,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _fontSizeLabel(FontSize fs) {
    switch (fs) {
      case FontSize.small:
        return 'Small';
      case FontSize.large:
        return 'Large';
      default:
        return 'Medium';
    }
  }

  void _showFontSizePicker(BuildContext context, SettingsProvider settings) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        elevation: 10,
        backgroundColor: Colors.white,
        child: Container(
          width: 380,
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.navyMid.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.format_size_rounded,
                      color: AppColors.navyMid,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Font Size',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navyDark,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.navyDark,
                      size: 20,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.md),
              ...FontSize.values.map((fs) {
                final isSelected = settings.fontSize == fs;
                double previewSize = fs == FontSize.small
                    ? 12.5
                    : (fs == FontSize.large ? 16 : 14);
                return Container(
                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.navyMid.withValues(alpha: 0.08)
                        : AppColors.lightBg.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.navyMid
                          : AppColors.navyMid.withValues(alpha: 0.1),
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: 2,
                      ),
                      title: Text(
                        _fontSizeLabel(fs),
                        style: GoogleFonts.poppins(
                          fontSize: previewSize,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? AppColors.navyMid
                              : AppColors.navyDark,
                        ),
                      ),
                      subtitle: Text(
                        fs == FontSize.small
                            ? 'Compact font for tighter layout'
                            : (fs == FontSize.large
                                ? 'Larger font for improved readability'
                                : 'Default standard font scaling'),
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: AppColors.lightSubText,
                        ),
                      ),
                      trailing: isSelected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.navyMid,
                              size: 22,
                            )
                          : const Icon(
                              Icons.radio_button_unchecked_rounded,
                              color: Colors.grey,
                              size: 20,
                            ),
                      onTap: () {
                        settings.setFontSize(fs);
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _showLanguagePicker(BuildContext context, SettingsProvider settings) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        elevation: 10,
        backgroundColor: Colors.white,
        child: Container(
          width: 400,
          constraints: const BoxConstraints(maxHeight: 500),
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.cyanDark.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.translate_rounded,
                      color: AppColors.cyanDark,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Select Language',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navyDark,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.navyDark,
                      size: 20,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: SettingsProvider.supportedLanguages.entries.map((
                    entry,
                  ) {
                    final isSelected =
                        settings.locale.languageCode == entry.key;
                    return Container(
                      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.cyanDark.withValues(alpha: 0.08)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: isSelected
                            ? Border.all(color: AppColors.cyanDark, width: 1.5)
                            : null,
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        child: ListTile(
                          dense: true,
                          title: Text(
                            entry.value,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? AppColors.cyanDark
                                  : AppColors.navyDark,
                            ),
                          ),
                          trailing: isSelected
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.cyanDark,
                                  size: 20,
                                )
                              : null,
                          onTap: () {
                            settings.setLanguage(entry.key);
                            Navigator.pop(ctx);
                          },
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
