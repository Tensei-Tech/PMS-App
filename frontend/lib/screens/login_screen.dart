// lib/screens/login_screen.dart
// Clean Email + Password Login Screen for Officer Portal.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../l10n/app_localizations.dart';

import '../services/api_config.dart';
import '../services/biometric_service.dart';
import '../services/lockout_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_constants.dart';
import '../utils/validators.dart';
import 'dashboard_screen.dart';
import 'forgot_password_screen.dart';
import '../widgets/app_logo.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final BiometricService _biometricService = BiometricService();
  final _formKey = GlobalKey<FormState>();
  final _govtEmailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _isLoading = false;
  String _loadingMessage = 'Authenticating...';
  Timer? _loadingTimer;
  bool _obscurePassword = true;

  // Brute-force lockout state
  final LockoutService _lockoutService = LockoutService();
  bool _isLockedOut = false;
  String _lockoutCountdown = '';
  Timer? _lockoutTimer;

  late AnimationController _fadeCtrl;
  late AnimationController _slideCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  Timer? _keepAliveTimer;

  @override
  void initState() {
    super.initState();
    // Pre-warm backend immediately to eliminate cold-start delay
    ApiConfig.prewarmBackend(force: true);

    // Keep backend warm while login screen is active (every 2.5 minutes)
    _keepAliveTimer =
        Timer.periodic(const Duration(minutes: 2, seconds: 30), (_) {
      ApiConfig.prewarmBackend(force: true);
    });

    _govtEmailCtrl.addListener(_onInputChanged);
    _passwordCtrl.addListener(_onInputChanged);

    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900));
    _slideCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 800));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeIn);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
        .animate(
            CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));
    _fadeCtrl.forward();
    _slideCtrl.forward();
    WidgetsBinding.instance.addObserver(this);

    _checkLockout();
    _loadStoredEmail();
  }

  void _onInputChanged() {
    // Proactively ping server as soon as user types
    if (_govtEmailCtrl.text.isNotEmpty || _passwordCtrl.text.isNotEmpty) {
      ApiConfig.prewarmBackend();
    }
  }

  Future<void> _checkLockout() async {
    final status = await _lockoutService.checkStatus();
    if (!mounted) return;
    if (status.isLocked) {
      setState(() {
        _isLockedOut = true;
        _lockoutCountdown = status.remainingLabel;
      });
      _lockoutTimer?.cancel();
      _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
        final s = await _lockoutService.checkStatus();
        if (!mounted) return;
        if (s.isLocked) {
          setState(() => _lockoutCountdown = s.remainingLabel);
        } else {
          _lockoutTimer?.cancel();
          setState(() {
            _isLockedOut = false;
            _lockoutCountdown = '';
          });
        }
      });
    } else {
      setState(() => _isLockedOut = false);
    }
  }

  Future<void> _loadStoredEmail() async {
    final auth = context.read<AuthProvider>();
    final storedEmail = await auth.getStoredGovtEmail();
    if (mounted && storedEmail.isNotEmpty) {
      setState(() {
        _govtEmailCtrl.text = storedEmail;
      });
    }
  }

  @override
  void dispose() {
    _loadingTimer?.cancel();
    _keepAliveTimer?.cancel();
    _govtEmailCtrl.removeListener(_onInputChanged);
    _passwordCtrl.removeListener(_onInputChanged);
    _fadeCtrl.dispose();
    _slideCtrl.dispose();
    _govtEmailCtrl.dispose();
    _passwordCtrl.dispose();
    _lockoutTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_isLockedOut) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Account locked. Try again in $_lockoutCountdown.',
              style: GoogleFonts.poppins()),
          backgroundColor: AppColors.dangerRed,
        ),
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _loadingMessage = 'Authenticating...';
    });

    _loadingTimer?.cancel();
    _loadingTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted && _isLoading) {
        setState(() => _loadingMessage = 'Connecting to secure server...');
      }
    });

    final auth = context.read<AuthProvider>();
    final email = _govtEmailCtrl.text.trim();
    final password = _passwordCtrl.text.trim();

    final loginError =
        await auth.loginByEmailAndPin(email: email, pin: password);
    _loadingTimer?.cancel();

    if (loginError != null) await _checkLockout();

    if (!mounted) return;

    if (loginError == null) {
      setState(() => _isLoading = false);
      Navigator.pushAndRemoveUntil(
        context,
        AppTheme.fadeSlideRoute(page: const DashboardScreen()),
        (_) => false,
      );
    } else {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(loginError, style: GoogleFonts.poppins()),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  Future<void> _handleBiometricLogin() async {
    final email = _govtEmailCtrl.text.trim();

    if (email.isEmpty) {
      _showBiometricAlertDialog(
        title: 'Email / Government ID Required',
        message:
            'Please enter your Government Email or ID in the input box first before using biometric sign-in.',
      );
      return;
    }

    final bool isConfigured =
        await _biometricService.isBiometricConfiguredForUser(email);
    if (!isConfigured) {
      _showBiometricAlertDialog(
        title: 'Biometric Not Configured for Profile',
        message:
            'Biometric login has not been set up for "$email" yet.\n\nPlease log in using your Password first, then navigate to Sidebar > Login Security Settings to setup your Fingerprint.',
      );
      return;
    }

    final bool isAvailable = await _biometricService.isBiometricAvailable();
    if (!isAvailable) {
      _showBiometricAlertDialog(
        title: 'Biometric Sensor Unavailable',
        message:
            'No biometric hardware sensor detected or no fingerprints are enrolled on this device.',
      );
      return;
    }

    final bool authenticated = await _biometricService.authenticate(
      localizedReason: 'Scan fingerprint to sign in as $email',
    );

    if (!mounted) return;

    if (authenticated) {
      if (_passwordCtrl.text.trim().isNotEmpty) {
        _handleLogin();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Biometric verified for $email! Enter your Password to complete sign-in.',
                style: GoogleFonts.poppins()),
            backgroundColor: AppColors.successGreen,
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Biometric authentication failed or cancelled.',
              style: GoogleFonts.poppins()),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  void _showBiometricAlertDialog(
      {required String title, required String message}) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: Colors.orange.shade50, shape: BoxShape.circle),
              child: Icon(Icons.fingerprint_rounded,
                  color: Colors.orange.shade800, size: 24),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: GoogleFonts.poppins(
              fontSize: 12.5, color: Colors.grey.shade800, height: 1.35),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navyDark,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: Text('Understood',
                style: GoogleFonts.poppins(
                    fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.lightTheme(),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              const AppLogo(size: 28),
              const SizedBox(width: 10),
              Text(
                'Police Management System',
                style: GoogleFonts.poppins(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyDark,
                ),
              ),
            ],
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: const Color(0xFFE2E8F0)),
          ),
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 780;
            final l10n = AppLocalizations.of(context);

            return SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.symmetric(
                horizontal: isWide ? 24 : 14,
                vertical: isWide ? 22 : 14,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: FadeTransition(
                    opacity: _fadeAnim,
                    child: SlideTransition(
                      position: _slideAnim,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildHeroHeaderBanner(isWide: isWide),
                          const SizedBox(height: 20),
                          if (isWide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: _buildSignInCard(l10n),
                                ),
                                const SizedBox(width: 18),
                                Expanded(
                                  flex: 2,
                                  child: _buildBiometricCard(),
                                ),
                              ],
                            )
                          else ...[
                            _buildSignInCard(l10n),
                            const SizedBox(height: 18),
                            _buildBiometricCard(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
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
                  'Officer Portal Sign In',
                  style: GoogleFonts.poppins(
                    fontSize: isWide ? 15.5 : 13.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Sign in with your government credentials or device biometrics',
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

  Widget _buildSignInCard(AppLocalizations? l10n) {
    return Container(
      decoration: _cardDecoration(),
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle('Sign In', Icons.login_rounded),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Divider(height: 1, color: Color(0xFFF1F5F9)),
            ),

            // Lockout Warning Banner
            if (_isLockedOut) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm + 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.dangerRed.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: AppColors.dangerRed.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_clock_rounded,
                      color: AppColors.dangerRed,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Account Temporarily Locked',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.dangerRed,
                            ),
                          ),
                          Text(
                            'Too many failed attempts. Try again in $_lockoutCountdown.',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: AppColors.dangerRed,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            _buildFieldLabel('GOVERNMENT EMAIL / ID'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _govtEmailCtrl,
              textInputAction: TextInputAction.next,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              style: GoogleFonts.poppins(
                color: AppColors.navyDark,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
              decoration: _inputDecoration(
                hintText: 'name@department.gov.in',
                prefixIcon: Icons.badge_outlined,
              ),
              validator: AppValidators.govtEmail,
            ),
            const SizedBox(height: AppSpacing.md),

            _buildFieldLabel('PASSWORD'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _passwordCtrl,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _handleLogin(),
              style: GoogleFonts.poppins(
                color: AppColors.navyDark,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
              decoration: _inputDecoration(
                hintText: 'Enter your password',
                prefixIcon: Icons.lock_outline_rounded,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: AppColors.lightSubText,
                    size: 20,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              validator: (v) {
                if (v == null || v.isEmpty) return 'Password is required';
                if (v.length < 6) {
                  return 'Password must be at least 6 characters';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),

            // Forgot Password Link
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    AppTheme.fadeSlideRoute(page: const ForgotPasswordScreen()),
                  );
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: 2,
                    horizontal: 2,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Forgot password?',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navyMid,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Login Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: (_isLoading || _isLockedOut) ? null : _handleLogin,
                icon: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.login_rounded, size: 20),
                label: Text(
                  _isLoading ? _loadingMessage : 'Sign In',
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navyMid,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      AppColors.navyMid.withValues(alpha: 0.7),
                  disabledForegroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  elevation: 0,
                ),
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            // Registration link
            Center(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l10n?.dontHaveAccount ?? "Don't have an account?",
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: AppColors.lightSubText,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pushNamedAndRemoveUntil(
                      context,
                      AppRoutes.register,
                      (_) => false,
                    ),
                    child: Text(
                      l10n?.register ?? 'Register',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppColors.navyMid,
                        fontWeight: FontWeight.w700,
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

  Widget _buildBiometricCard() {
    return Container(
      decoration: _cardDecoration(),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('Biometric Access', Icons.fingerprint_rounded),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.verified_user_outlined,
                  color: AppColors.navyMid,
                  size: 19,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Fingerprint Login',
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navyDark,
                      ),
                    ),
                    Text(
                      'Quick sign-in with enrolled device biometrics',
                      style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        color: AppColors.lightSubText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed:
                  (_isLoading || _isLockedOut) ? null : _handleBiometricLogin,
              icon: const Icon(
                Icons.fingerprint_rounded,
                color: AppColors.navyDark,
                size: 20,
              ),
              label: Text(
                'Sign In with Biometrics',
                style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyDark,
                ),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                side: const BorderSide(color: AppColors.navyDark, width: 1.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          Text(
            'SIGN-IN GUIDELINES',
            style: GoogleFonts.poppins(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.lightSubText,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 8),
          _guidelineRow('Enter your Government Email before scanning'),
          const SizedBox(height: 6),
          _guidelineRow('Enable biometrics in Login & Security settings'),
          const SizedBox(height: 6),
          _guidelineRow('Keep station credentials confidential'),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const SizedBox(
                  width: 36,
                  child: Center(
                    child: Icon(
                      Icons.shield_outlined,
                      color: AppColors.navyMid,
                      size: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Credentials are protected with standard encryption.',
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      color: AppColors.lightSubText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.navyMid.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: AppColors.navyMid),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.navyDark,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFieldLabel(String label) {
    return Text(
      label,
      style: GoogleFonts.poppins(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: AppColors.lightSubText,
        letterSpacing: 0.6,
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.poppins(
        color: Colors.grey.shade400,
        fontSize: 13,
      ),
      prefixIcon: Icon(
        prefixIcon,
        color: AppColors.navyMid,
        size: 20,
      ),
      suffixIcon: suffixIcon,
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
        borderSide: const BorderSide(color: AppColors.navyMid, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.dangerRed, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.dangerRed, width: 1.5),
      ),
    );
  }

  Widget _guidelineRow(String text) {
    return Row(
      children: [
        const SizedBox(
          width: 36,
          child: Center(
            child: Icon(
              Icons.check_circle_outline_rounded,
              size: 15,
              color: AppColors.navyMid,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: AppColors.lightSubText,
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
