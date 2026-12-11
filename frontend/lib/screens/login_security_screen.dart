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
          horizontal: isWide ? 24 : 12,
          vertical: isWide ? 22 : 10,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isWide ? 960 : 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeroHeaderBanner(isWide: isWide),
                SizedBox(height: isWide ? 20 : 10),
                if (isWide)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 3,
                          child:
                              _buildChangePasswordSection(auth, isWide: true),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 2,
                          child:
                              _buildSecurityOverviewSection(auth, isWide: true),
                        ),
                      ],
                    ),
                  )
                else ...[
                  _buildChangePasswordSection(auth, isWide: false),
                  const SizedBox(height: 10),
                  _buildSecurityOverviewSection(auth, isWide: false),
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
        horizontal: isWide ? 20 : 12,
        vertical: isWide ? 18 : 10,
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
            width: isWide ? 44 : 36,
            height: isWide ? 44 : 36,
            decoration: BoxDecoration(
              color: AppColors.goldPrimary.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(isWide ? 12 : 10),
              border: Border.all(
                color: AppColors.goldPrimary.withValues(alpha: 0.4),
                width: 1.2,
              ),
            ),
            child: Icon(
              Icons.security_rounded,
              color: AppColors.goldLight,
              size: isWide ? 22 : 18,
            ),
          ),
          SizedBox(width: isWide ? 14 : 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Account Security & Credentials',
                  style: GoogleFonts.poppins(
                    fontSize: isWide ? 15.5 : 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: isWide ? 2 : 1),
                Text(
                  'Manage your password and biometric authentication settings',
                  style: GoogleFonts.poppins(
                    fontSize: isWide ? 12 : 11,
                    color: Colors.white.withValues(alpha: 0.85),
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChangePasswordSection(AuthProvider auth,
      {required bool isWide}) {
    final dividerPad = EdgeInsets.symmetric(vertical: isWide ? 14 : 8);
    final fieldGap = SizedBox(height: isWide ? AppSpacing.md : 8);

    return Container(
      decoration: _cardDecoration(),
      padding: EdgeInsets.all(isWide ? 20 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(
            'Change Password',
            Icons.lock_reset_rounded,
            isWide: isWide,
          ),
          Padding(
            padding: dividerPad,
            child: const Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          _buildPasswordInputField(
            label: 'CURRENT PASSWORD',
            hintText: 'Enter current password',
            controller: _oldPasswordCtrl,
            isObscured: !_showOldPassword,
            onToggleVisibility: () =>
                setState(() => _showOldPassword = !_showOldPassword),
            disableAutofill: true,
            compact: !isWide,
          ),
          fieldGap,
          _buildPasswordInputField(
            label: 'NEW PASSWORD',
            hintText: 'Minimum 6 characters',
            controller: _newPasswordCtrl,
            isObscured: !_showNewPassword,
            onToggleVisibility: () =>
                setState(() => _showNewPassword = !_showNewPassword),
            compact: !isWide,
          ),
          fieldGap,
          _buildPasswordInputField(
            label: 'CONFIRM NEW PASSWORD',
            hintText: 'Re-enter new password',
            controller: _confirmPasswordCtrl,
            isObscured: !_showConfirmPassword,
            onToggleVisibility: () => setState(
              () => _showConfirmPassword = !_showConfirmPassword,
            ),
            compact: !isWide,
          ),
          SizedBox(height: isWide ? AppSpacing.lg : 12),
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
                  : Icon(
                      Icons.check_circle_outline_rounded,
                      size: isWide ? 20 : 18,
                    ),
              label: Text(
                _isChangingPassword
                    ? 'Updating Password...'
                    : 'Update Password',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  fontSize: isWide ? 15 : 13.5,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navyMid,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(vertical: isWide ? 14 : 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordInputField({
    required String label,
    required String hintText,
    required TextEditingController controller,
    required bool isObscured,
    required VoidCallback onToggleVisibility,
    bool disableAutofill = false,
    bool compact = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: compact ? 10 : 11,
            fontWeight: FontWeight.w600,
            color: AppColors.lightSubText,
            letterSpacing: 0.6,
          ),
        ),
        SizedBox(height: compact ? 3 : 6),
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
            fontSize: compact ? 13 : 14,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            isDense: compact,
            hintText: hintText,
            hintStyle: GoogleFonts.poppins(
              color: Colors.grey.shade400,
              fontSize: compact ? 12 : 13,
            ),
            prefixIcon: Icon(
              Icons.lock_outline_rounded,
              color: AppColors.navyMid,
              size: compact ? 18 : 20,
            ),
            prefixIconConstraints: compact
                ? const BoxConstraints(minWidth: 38, minHeight: 36)
                : null,
            suffixIcon: IconButton(
              padding: compact ? EdgeInsets.zero : null,
              constraints: compact
                  ? const BoxConstraints(minWidth: 38, minHeight: 36)
                  : null,
              icon: Icon(
                isObscured
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AppColors.lightSubText,
                size: compact ? 18 : 20,
              ),
              onPressed: onToggleVisibility,
            ),
            suffixIconConstraints: compact
                ? const BoxConstraints(minWidth: 38, minHeight: 36)
                : null,
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            contentPadding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 14,
              vertical: compact ? 9 : 12,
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

  Widget _buildSecurityOverviewSection(
    AuthProvider auth, {
    required bool isWide,
  }) {
    final officerName =
        auth.fullName.isNotEmpty ? auth.fullName : 'Logged-in Officer';
    final roleLine = [
      if (auth.designation.isNotEmpty) auth.designation,
      if (auth.stationName.isNotEmpty) auth.stationName,
    ].join(' • ');
    final iconBox = isWide ? 36.0 : 30.0;
    final iconSize = isWide ? 19.0 : 16.0;
    final gap = isWide ? 14.0 : 10.0;
    final dividerPad = EdgeInsets.symmetric(vertical: isWide ? 14 : 8);

    final card = Container(
      decoration: _cardDecoration(),
      padding: EdgeInsets.all(isWide ? 20 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(
            'Security & Biometrics',
            Icons.fingerprint_rounded,
            isWide: isWide,
          ),
          Padding(
            padding: dividerPad,
            child: const Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          Row(
            children: [
              Container(
                width: iconBox,
                height: iconBox,
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(isWide ? 10 : 8),
                ),
                child: Icon(
                  Icons.verified_user_outlined,
                  color: AppColors.navyMid,
                  size: iconSize,
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      officerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: isWide ? 13.5 : 12.5,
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
                          fontSize: isWide ? 11.5 : 10.5,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: dividerPad,
            child: const Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          Consumer<SettingsProvider>(
            builder: (context, settings, _) {
              final isEnabled = settings.isBiometricEnabled;
              return Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  onTap: _isProcessingBiometric
                      ? null
                      : () => _toggleBiometric(!isEnabled, settings),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: isWide ? 4 : 0),
                    child: Row(
                      children: [
                        Container(
                          width: iconBox,
                          height: iconBox,
                          decoration: BoxDecoration(
                            color: isEnabled
                                ? const Color(0xFFECFDF5)
                                : const Color(0xFFEEF2FF),
                            borderRadius:
                                BorderRadius.circular(isWide ? 10 : 8),
                          ),
                          child: Icon(
                            Icons.fingerprint_rounded,
                            color: isEnabled
                                ? const Color(0xFF15803D)
                                : AppColors.navyMid,
                            size: iconSize,
                          ),
                        ),
                        SizedBox(width: gap),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Fingerprint Login',
                                style: GoogleFonts.poppins(
                                  fontSize: isWide ? 13 : 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.navyDark,
                                ),
                              ),
                              Text(
                                isEnabled
                                    ? 'Active for instant unlock'
                                    : 'Use device biometrics',
                                style: GoogleFonts.poppins(
                                  fontSize: isWide ? 11 : 10.5,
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
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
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
          Padding(
            padding: dividerPad,
            child: const Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          Text(
            'PASSWORD GUIDELINES',
            style: GoogleFonts.poppins(
              fontSize: isWide ? 10.5 : 10,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF64748B),
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: isWide ? 8 : 5),
          _guidelineRow('Use at least 6 characters', isWide: isWide),
          SizedBox(height: isWide ? 6 : 3),
          _guidelineRow('Avoid reusing previous passwords', isWide: isWide),
          SizedBox(height: isWide ? 6 : 3),
          _guidelineRow(
            'Keep station credentials confidential',
            isWide: isWide,
          ),
        ],
      ),
    );

    return card;
  }

  Widget _guidelineRow(String text, {required bool isWide}) {
    return Row(
      children: [
        SizedBox(
          width: isWide ? 36 : 30,
          child: Center(
            child: Icon(
              Icons.check_circle_outline_rounded,
              size: isWide ? 15 : 14,
              color: AppColors.navyMid,
            ),
          ),
        ),
        SizedBox(width: isWide ? 14 : 10),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: isWide ? 12 : 11,
              color: const Color(0xFF475569),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(
    String title,
    IconData icon, {
    required bool isWide,
  }) {
    return Row(
      children: [
        Container(
          width: isWide ? 36 : 30,
          height: isWide ? 36 : 30,
          decoration: BoxDecoration(
            color: AppColors.navyMid.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(isWide ? 10 : 8),
          ),
          child: Icon(icon, size: isWide ? 19 : 16, color: AppColors.navyMid),
        ),
        SizedBox(width: isWide ? 14 : 10),
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: isWide ? 16 : 14.5,
              fontWeight: FontWeight.w700,
              color: AppColors.navyDark,
              letterSpacing: 0.2,
            ),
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
