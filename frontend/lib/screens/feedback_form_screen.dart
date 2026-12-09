// lib/screens/feedback_form_screen.dart

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../services/feedback_service.dart';
import '../providers/auth_provider.dart';
import '../l10n/app_localizations.dart';

class FeedbackFormScreen extends StatefulWidget {
  const FeedbackFormScreen({super.key});

  @override
  State<FeedbackFormScreen> createState() => _FeedbackFormScreenState();
}

class _FeedbackFormScreenState extends State<FeedbackFormScreen> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _feedbackCtrl = TextEditingController();

  String _selectedCategory = 'Suggestion';
  bool _isSubmitting = false;
  bool? _attemptedSubmit;

  static const List<({String label, IconData icon, String hint})>
      _categorySpecs = [
    (
      label: 'Suggestion',
      icon: Icons.lightbulb_outline_rounded,
      hint: 'What works well or could be easier in PMS?',
    ),
    (
      label: 'Bug / Issue',
      icon: Icons.bug_report_outlined,
      hint: 'Which screen had an issue, and what happened?',
    ),
    (
      label: 'Feature Request',
      icon: Icons.extension_outlined,
      hint: 'What new tool or option would help your station?',
    ),
    (
      label: 'General',
      icon: Icons.chat_bubble_outline_rounded,
      hint: 'Share any question or note for the PMS team...',
    ),
  ];

  String get _currentMessageHint {
    for (final cat in _categorySpecs) {
      if (cat.label == _selectedCategory) return cat.hint;
    }
    return 'Write your feedback here...';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.read<AuthProvider>();
    if (_nameCtrl.text.isEmpty && auth.fullName.isNotEmpty) {
      _nameCtrl.text = auth.fullName;
    }
    if (_emailCtrl.text.isEmpty && auth.email.isNotEmpty) {
      _emailCtrl.text = auth.email;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _feedbackCtrl.dispose();
    super.dispose();
  }

  String? _validateName(String? val) {
    final v = val?.trim() ?? '';
    if (v.isEmpty) return 'Name is required';
    if (v.length < 2) return 'Enter a valid name';
    return null;
  }

  String? _validateGovtEmail(String? val) {
    final v = val?.trim() ?? '';
    if (v.isEmpty) return 'Government email is required';
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$',
    );
    if (!emailRegex.hasMatch(v)) return 'Enter a valid email address';
    return null;
  }

  String? _validateMessage(String? val) {
    final v = val?.trim() ?? '';
    if (v.isEmpty) return 'Please enter your feedback';
    if (v.length < 10) return 'Message must be at least 10 characters';
    return null;
  }

  void _submitFeedback() async {
    if (_attemptedSubmit != true) {
      setState(() => _attemptedSubmit = true);
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    try {
      final success = await FeedbackService().submitFeedback(
        name: _nameCtrl.text,
        email: _emailCtrl.text,
        category: _selectedCategory,
        message: _feedbackCtrl.text.trim(),
      );

      if (success) {
        if (mounted) {
          _feedbackCtrl.clear();

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Colors.white),
                  const SizedBox(width: 10),
                  Text(
                    'Thank you! Your feedback has been submitted.',
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              backgroundColor: AppColors.successGreen,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              margin: const EdgeInsets.all(AppSpacing.md),
            ),
          );
          Navigator.pop(context);
        }
      } else {
        throw Exception('Failed to submit feedback');
      }
    } catch (e) {
      debugPrint('Error submitting feedback: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline_rounded, color: Colors.white),
                const SizedBox(width: 10),
                Text(
                  'Failed to submit. Please check your connection.',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.dangerRed,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            margin: const EdgeInsets.all(AppSpacing.md),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.watch<AuthProvider>();
    if (_nameCtrl.text.isEmpty && auth.fullName.isNotEmpty) {
      _nameCtrl.text = auth.fullName;
    }
    if (_emailCtrl.text.isEmpty && auth.email.isNotEmpty) {
      _emailCtrl.text = auth.email;
    }

    final isWide = MediaQuery.of(context).size.width >= 600;
    final hasVerifiedOfficer =
        _nameCtrl.text.trim().isNotEmpty && _emailCtrl.text.trim().isNotEmpty;
    final autoValidate = (_attemptedSubmit ?? false)
        ? AutovalidateMode.onUserInteraction
        : AutovalidateMode.disabled;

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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.feedback,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: AppColors.navyDark,
              ),
            ),
            Text(
              'Share suggestions or report issues',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: const Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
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
            horizontal: isWide ? 24 : 12,
            vertical: isWide ? 20 : 12,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Container(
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
                padding: EdgeInsets.all(isWide ? 20 : 14),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (hasVerifiedOfficer)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.navyMid.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.person_outline_rounded,
                                    color: AppColors.navyMid, size: 17),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Sending as ${_nameCtrl.text.trim()}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.poppins(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.navyDark,
                                      ),
                                    ),
                                    Text(
                                      _emailCtrl.text.trim(),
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
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.successGreen
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  'Verified',
                                  style: GoogleFonts.poppins(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.successGreen,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildLabel(l10n.fullName),
                                  const SizedBox(height: 4),
                                  _buildTextFormField(
                                    controller: _nameCtrl,
                                    hintText: l10n.fullName,
                                    icon: Icons.person_rounded,
                                    keyboardType: TextInputType.name,
                                    validator: _validateName,
                                    autovalidateMode: autoValidate,
                                    compact: !isWide,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildLabel(l10n.govGmail),
                                  const SizedBox(height: 4),
                                  _buildTextFormField(
                                    controller: _emailCtrl,
                                    hintText: 'name@dept.gov.in',
                                    icon: Icons.email_rounded,
                                    keyboardType: TextInputType.emailAddress,
                                    validator: _validateGovtEmail,
                                    autovalidateMode: autoValidate,
                                    compact: !isWide,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      SizedBox(height: isWide ? 14 : 10),
                      _buildLabel('What is this about?'),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _categorySpecs.map((cat) {
                          final isSelected = _selectedCategory == cat.label;
                          return ChoiceChip(
                            showCheckmark: false,
                            avatar: Icon(
                              cat.icon,
                              size: 15,
                              color:
                                  isSelected ? Colors.white : AppColors.navyMid,
                            ),
                            label: Text(
                              cat.label,
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: isSelected
                                    ? Colors.white
                                    : AppColors.navyDark,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: AppColors.navyMid,
                            backgroundColor: const Color(0xFFF8FAFC),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              side: BorderSide(
                                color: isSelected
                                    ? AppColors.navyMid
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            onSelected: (selected) {
                              if (selected) {
                                setState(() => _selectedCategory = cat.label);
                              }
                            },
                          );
                        }).toList(),
                      ),
                      SizedBox(height: isWide ? 14 : 10),
                      Builder(
                        builder: (_) {
                          final len = _feedbackCtrl.text.trim().length;
                          final isReady = len >= 10;
                          return Row(
                            children: [
                              Expanded(child: _buildLabel('Your Message *')),
                              Text(
                                isReady
                                    ? 'Ready to send'
                                    : (len == 0
                                        ? 'Min 10 characters'
                                        : '$len/10 min characters'),
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isReady
                                      ? AppColors.successGreen
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _feedbackCtrl,
                        maxLines: isWide ? 5 : 3,
                        autovalidateMode: autoValidate,
                        onChanged: (_) => setState(() {}),
                        validator: _validateMessage,
                        style: GoogleFonts.poppins(
                          fontSize: 13.5,
                          color: AppColors.lightText,
                        ),
                        decoration: InputDecoration(
                          hintText: _currentMessageHint,
                          hintStyle: GoogleFonts.poppins(
                            fontSize: 12.5,
                            color:
                                AppColors.lightSubText.withValues(alpha: 0.7),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          contentPadding: const EdgeInsets.all(12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide:
                                const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide:
                                const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(
                              color: AppColors.navyMid,
                              width: 1.5,
                            ),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(
                              color: AppColors.dangerRed,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: isWide ? 16 : 12),
                      SizedBox(
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: _isSubmitting ? null : _submitFeedback,
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send_rounded, size: 18),
                          label: Text(
                            _isSubmitting ? 'Sending...' : 'Send Feedback',
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.navyMid,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.poppins(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: AppColors.navyDark,
      ),
    );
  }

  Widget _buildTextFormField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    required TextInputType keyboardType,
    required String? Function(String?) validator,
    required AutovalidateMode autovalidateMode,
    bool compact = false,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      autovalidateMode: autovalidateMode,
      validator: validator,
      style: GoogleFonts.poppins(fontSize: 13.5, color: AppColors.lightText),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: GoogleFonts.poppins(
          fontSize: 12.5,
          color: AppColors.lightSubText,
        ),
        prefixIcon:
            Icon(icon, color: AppColors.navyMid, size: compact ? 17 : 19),
        prefixIconConstraints:
            compact ? const BoxConstraints(minWidth: 34, minHeight: 34) : null,
        isDense: compact,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.navyMid, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.dangerRed, width: 1.5),
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: compact ? 10 : 12,
        ),
      ),
    );
  }
}
