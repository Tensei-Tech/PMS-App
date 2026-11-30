import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';
import '../providers/settings_provider.dart';

import '../services/biometric_service.dart';

class LoginSecurityScreen extends StatefulWidget {
  const LoginSecurityScreen({super.key});

  @override
  State<LoginSecurityScreen> createState() => _LoginSecurityScreenState();
}

class _LoginSecurityScreenState extends State<LoginSecurityScreen> {
  final BiometricService _biometricService = BiometricService();
  final _oldPasswordCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  bool _showOldPassword = false;
  bool _showNewPassword = false;
  bool _showConfirmPassword = false;

  bool _isChangingPassword = false;
  bool _isProcessingBiometric = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _oldPasswordCtrl.clear();
        _newPasswordCtrl.clear();
        _confirmPasswordCtrl.clear();
      }
    });
  }

  @override
  void dispose() {
    _oldPasswordCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleBiometric(bool val, SettingsProvider settings) async {
    if (_isProcessingBiometric) return;

    final auth = context.read<AuthProvider>();
    final userEmail = auth.email;

    if (mounted) setState(() => _isProcessingBiometric = true);

    try {
      if (val) {
        // Enforce live hardware sensor check before enabling
        final bool isAvailable = await _biometricService.isBiometricAvailable();
        if (!isAvailable) {
          if (mounted) {
            _snack(
              'Biometric hardware sensor is unavailable or no fingerprints are enrolled on this device.',
              AppColors.dangerRed,
            );
          }
          return;
        }

        final bool authenticated = await _biometricService.authenticate(
          localizedReason:
              'Scan fingerprint to verify biometric setup for your account ($userEmail)',
        );

        if (!authenticated) {
          if (mounted) {
            _snack(
              'Biometric verification cancelled or failed. Setup aborted.',
              AppColors.warningOrange,
            );
          }
          return;
        }

        await _biometricService.setBiometricConfiguredForUser(userEmail, true);
        await settings.setBiometricEnabled(true);
        if (mounted) {
          _snack(
            'Biometric authentication verified and enabled for your profile.',
            AppColors.successGreen,
          );
        }
      } else {
        await _biometricService.setBiometricConfiguredForUser(userEmail, false);
        await settings.setBiometricEnabled(false);
        if (mounted) {
          _snack(
            'Biometric login disabled for your profile.',
            AppColors.navyDark,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        _snack('Could not update biometric setting.', AppColors.dangerRed);
      }
    } finally {
      if (mounted) setState(() => _isProcessingBiometric = false);
    }
  }

  void _changePassword(AuthProvider auth) async {
    final oldPassword = _oldPasswordCtrl.text.trim();
    final newPassword = _newPasswordCtrl.text.trim();
    final confirmPassword = _confirmPasswordCtrl.text.trim();

    if (oldPassword.isEmpty) {
      _snack('Please enter your current password.', AppColors.warningOrange);
      return;
    }
    if (newPassword.length < 6) {
      _snack(
        'New password must be at least 6 characters.',
        AppColors.warningOrange,
      );
      return;
    }
    if (oldPassword == newPassword) {
      _snack(
        'New password cannot be the same as current password.',
        AppColors.warningOrange,
      );
      return;
    }
    if (newPassword != confirmPassword) {
      _snack(
        'New password and confirm password do not match.',
        AppColors.warningOrange,
      );
      return;
    }

    setState(() => _isChangingPassword = true);
    try {
      final ok = await auth.changePassword(oldPassword, newPassword);
      if (!mounted) return;
      if (ok) {
        _oldPasswordCtrl.clear();
        _newPasswordCtrl.clear();
        _confirmPasswordCtrl.clear();
        _snack('Password updated successfully!', AppColors.successGreen);
      } else {
        _snack('Current password is incorrect.', AppColors.dangerRed);
      }
    } finally {
      if (mounted) setState(() => _isChangingPassword = false);
    }
  }

  void _snack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w500,
          ),
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        margin: const EdgeInsets.all(AppSpacing.md),
      ),
    );
  }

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
          'Login & Security',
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
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.symmetric(
          horizontal: isWide ? 24 : 14,
          vertical: isWide ? 22 : 14,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeroHeaderBanner(isWide: isWide),
                const SizedBox(height: 20),
                if (isWide)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 3,
                          child: _buildChangePasswordSection(auth),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 2,
                          child: _buildSecurityOverviewSection(
                            auth,
                            stretch: true,
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  _buildChangePasswordSection(auth),
                  const SizedBox(height: 18),
                  _buildSecurityOverviewSection(auth, stretch: false),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeaderBanner({required bool isWide}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 20 : 14,
        vertical: isWide ? 18 : 14,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.navyDark, AppColors.navyMid],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.goldPrimary.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.goldPrimary.withValues(alpha: 0.4),
                width: 1.2,
              ),
            ),
            child: const Icon(
              Icons.security_rounded,
              color: AppColors.goldLight,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Account Security & Credentials',
                  style: GoogleFonts.poppins(
                    fontSize: isWide ? 15.5 : 13.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Manage your password and biometric authentication settings',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.85),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChangePasswordSection(AuthProvider auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Change Password', Icons.lock_reset_rounded),
        const SizedBox(height: AppSpacing.sm),
        Container(
          decoration: _cardDecoration(),
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPasswordInputField(
                label: 'CURRENT PASSWORD',
                hintText: 'Enter current password',
                controller: _oldPasswordCtrl,
                isObscured: !_showOldPassword,
                onToggleVisibility: () =>
                    setState(() => _showOldPassword = !_showOldPassword),
                disableAutofill: true,
              ),
              const SizedBox(height: AppSpacing.md),
              _buildPasswordInputField(
                label: 'NEW PASSWORD',
                hintText: 'Minimum 6 characters',
                controller: _newPasswordCtrl,
                isObscured: !_showNewPassword,
                onToggleVisibility: () =>
                    setState(() => _showNewPassword = !_showNewPassword),
              ),
              const SizedBox(height: AppSpacing.md),
              _buildPasswordInputField(
                label: 'CONFIRM NEW PASSWORD',
                hintText: 'Re-enter new password',
                controller: _confirmPasswordCtrl,
                isObscured: !_showConfirmPassword,
                onToggleVisibility: () => setState(
                  () => _showConfirmPassword = !_showConfirmPassword,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed:
                      _isChangingPassword ? null : () => _changePassword(auth),
                  icon: _isChangingPassword
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 20,
                        ),
                  label: Text(
                    _isChangingPassword
                        ? 'Updating Password...'
                        : 'Update Password',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navyMid,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordInputField({
    required String label,
    required String hintText,
    required TextEditingController controller,
    required bool isObscured,
    required VoidCallback onToggleVisibility,
    bool disableAutofill = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.lightSubText,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          obscureText: isObscured,
          enableSuggestions: !disableAutofill,
          autocorrect: false,
          enableInteractiveSelection: true,
          autofillHints:
              disableAutofill ? null : const [AutofillHints.newPassword],
          style: GoogleFonts.poppins(
            color: AppColors.navyDark,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: GoogleFonts.poppins(
              color: Colors.grey.shade400,
              fontSize: 13,
            ),
            prefixIcon: const Icon(
              Icons.lock_outline_rounded,
              color: AppColors.navyMid,
              size: 20,
            ),
            suffixIcon: IconButton(
              icon: Icon(
                isObscured
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AppColors.lightSubText,
                size: 20,
              ),
              onPressed: onToggleVisibility,
            ),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  const BorderSide(color: AppColors.navyMid, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSecurityOverviewSection(AuthProvider auth,
      {required bool stretch}) {
    final officerName =
        auth.fullName.isNotEmpty ? auth.fullName : 'Logged-in Officer';
    final roleLine = [
      if (auth.designation.isNotEmpty) auth.designation,
      if (auth.stationName.isNotEmpty) auth.stationName,
    ].join(' • ');

    final card = Container(
      decoration: _cardDecoration(),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.verified_user_outlined,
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
                      officerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navyDark,
                      ),
                    ),
                    if (roleLine.isNotEmpty)
                      Text(
                        roleLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          Consumer<SettingsProvider>(
            builder: (context, settings, _) {
              final isEnabled = settings.isBiometricEnabled;
              return Material(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: _isProcessingBiometric
                      ? null
                      : () => _toggleBiometric(!isEnabled, settings),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isEnabled
                                ? const Color(0xFFECFDF5)
                                : const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.fingerprint_rounded,
                            color: isEnabled
                                ? const Color(0xFF15803D)
                                : AppColors.navyMid,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Fingerprint Login',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.navyDark,
                                ),
                              ),
                              Text(
                                isEnabled
                                    ? 'Active for instant unlock'
                                    : 'Use device biometrics',
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  color: isEnabled
                                      ? const Color(0xFF15803D)
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: isEnabled,
                          activeTrackColor: const Color(0xFF16A34A),
                          onChanged: _isProcessingBiometric
                              ? null
                              : (val) => _toggleBiometric(val, settings),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          Text(
            'PASSWORD GUIDELINES',
            style: GoogleFonts.poppins(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF64748B),
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 8),
          _guidelineRow('Use at least 6 characters'),
          const SizedBox(height: 6),
          _guidelineRow('Avoid reusing previous passwords'),
          const SizedBox(height: 6),
          _guidelineRow('Keep station credentials confidential'),
          if (stretch) const Spacer(),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.shield_outlined,
                  color: AppColors.navyMid,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Credentials are protected with standard encryption.',
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      color: const Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(
          'Security & Biometrics',
          Icons.fingerprint_rounded,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (stretch) Expanded(child: card) else card,
      ],
    );
  }

  Widget _guidelineRow(String text) {
    return Row(
      children: [
        const Icon(
          Icons.check_circle_outline_rounded,
          size: 15,
          color: AppColors.navyMid,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: const Color(0xFF475569),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppColors.navyMid.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Icon(icon, size: 18, color: AppColors.navyMid),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.navyDark,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE2E8F0)),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF0F172A).withValues(alpha: 0.04),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }
}
