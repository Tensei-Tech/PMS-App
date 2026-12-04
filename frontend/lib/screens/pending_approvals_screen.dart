// lib/screens/pending_approvals_screen.dart
// PostgreSQL-powered officer registration approval screen for superiors in hierarchy.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/pending_approvals_scope.dart';
import '../widgets/modern_page_shell.dart';
import '../widgets/officer_details_dialog.dart';

/// Pending officer registration / access requests for superiors in hierarchy.
class PendingApprovalsScreen extends StatefulWidget {
  const PendingApprovalsScreen({super.key});

  @override
  State<PendingApprovalsScreen> createState() => _PendingApprovalsScreenState();
}

class _PendingApprovalsScreenState extends State<PendingApprovalsScreen> {
  final ApiService _apiService = ApiService();
  final Set<String> _processingUids = {};
  List<Map<String, dynamic>> _pendingRequests = [];
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _fetchRequests();
      }
    });
  }

  Future<void> _fetchRequests() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final auth = context.read<AuthProvider>();
      if (!auth.isInitialized) {
        int attempts = 0;
        while (!auth.isInitialized && attempts < 30) {
          await Future.delayed(const Duration(milliseconds: 100));
          attempts++;
        }
      }

      final response = await _apiService.getPendingOfficerApprovals();
      if (!mounted) return;

      if (response.isSuccess && response.data is List) {
        setState(() {
          _pendingRequests =
              (response.data as List).cast<Map<String, dynamic>>();
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = response.errorMessage ?? 'Failed to load requests';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _approve(String uid, String name) async {
    if (_processingUids.contains(uid)) return;
    setState(() => _processingUids.add(uid));

    try {
      final response =
          await _apiService.approveOrRejectOfficer(uid, action: 'approve');
      if (!mounted) return;

      if (response.isSuccess) {
        setState(() {
          _pendingRequests.removeWhere((r) =>
              r['registration_uid'] == uid ||
              r['id'] == uid ||
              r['id'] == 'off-$uid' ||
              r['id'] == 'pub-$uid');
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$name approved successfully.',
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: AppColors.successGreen,
          ),
        );
        _fetchRequests();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              response.errorMessage ?? 'Approval failed',
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: AppColors.dangerRed,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Approval error: $e',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _processingUids.remove(uid));
    }
  }

  Future<void> _reject(String uid, String name) async {
    if (_processingUids.contains(uid)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Reject registration?',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Reject $name\'s access request?',
          style: GoogleFonts.poppins(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerRed,
            ),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _processingUids.add(uid));
    try {
      final response =
          await _apiService.approveOrRejectOfficer(uid, action: 'reject');
      if (!mounted) return;

      if (response.isSuccess) {
        setState(() {
          _pendingRequests.removeWhere((r) =>
              r['registration_uid'] == uid ||
              r['id'] == uid ||
              r['id'] == 'off-$uid' ||
              r['id'] == 'pub-$uid');
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$name rejected.',
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: AppColors.warningOrange,
          ),
        );
        _fetchRequests();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              response.errorMessage ?? 'Rejection failed',
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: AppColors.dangerRed,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Rejection error: $e',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _processingUids.remove(uid));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canReview = PendingApprovalsScope.canReviewRegistrations(auth);

    return ModernPageShell(
      title: 'Pending Approvals',
      heroTitle: 'Officer Registration Approvals',
      heroSubtitle: PendingApprovalsScope.scopeDescription(auth),
      heroIcon: Icons.how_to_reg_rounded,
      appBarActions: [
        if (canReview && !_isLoading)
          IconButton(
            tooltip: 'Refresh approvals',
            onPressed: _fetchRequests,
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppColors.navyDark,
            ),
          ),
      ],
      heroTrailing: canReview && !_isLoading && _errorMessage == null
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
                '${_pendingRequests.length} Pending',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            )
          : null,
      child: !canReview
          ? _AccessDeniedState(designation: auth.designation)
          : _isLoading
              ? _buildStateCard(
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                )
              : _errorMessage != null
                  ? _EmptyState(
                      icon: _errorMessage!.contains('Authentication')
                          ? Icons.lock_outline_rounded
                          : Icons.error_outline_rounded,
                      title: _errorMessage!.contains('Authentication')
                          ? 'Sign In Required'
                          : 'Could not load requests',
                      subtitle: _errorMessage!.contains('Authentication')
                          ? 'Please sign in with your officer credentials to view pending registration approvals.'
                          : _errorMessage!,
                    )
                  : _pendingRequests.isEmpty
                      ? const _EmptyState(
                          icon: Icons.check_circle_outline_rounded,
                          title: 'No pending approvals',
                          subtitle:
                              'Registration requests in your jurisdiction will appear here.',
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 720;
                            if (!isWide) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: _pendingRequests
                                    .map(
                                      (req) => Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 12),
                                        child: _buildApprovalCard(req),
                                      ),
                                    )
                                    .toList(),
                              );
                            }

                            final rows = <Widget>[];
                            for (var i = 0;
                                i < _pendingRequests.length;
                                i += 2) {
                              final left =
                                  _buildApprovalCard(_pendingRequests[i]);
                              final right = i + 1 < _pendingRequests.length
                                  ? _buildApprovalCard(_pendingRequests[i + 1])
                                  : const SizedBox.shrink();
                              rows.add(
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(child: left),
                                        const SizedBox(width: 14),
                                        Expanded(child: right),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: rows,
                            );
                          },
                        ),
    );
  }

  Widget _buildStateCard({required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: child,
    );
  }

  Widget _buildApprovalCard(Map<String, dynamic> req) {
    final uid =
        req['registration_uid']?.toString() ?? req['id']?.toString() ?? '';
    final rawTitle = req['title']?.toString() ?? 'Registration Request';
    final body = req['body']?.toString() ?? '';
    final station = req['target_station']?.toString() ??
        req['station_name']?.toString() ??
        '';
    final district =
        req['target_district']?.toString() ?? req['district']?.toString() ?? '';
    final busy = _processingUids.contains(uid);

    String officerTitle = req['name']?.toString() ?? '';
    if (officerTitle.isEmpty) {
      if (body.startsWith('Officer ')) {
        final parts = body.replaceFirst('Officer ', '').split(' registered');
        officerTitle = parts[0];
      } else {
        officerTitle = rawTitle
            .replaceAll('New Officer System-Wide ', '')
            .replaceAll(' Registration Pending', '');
      }
    }

    String locationTag = '';
    if (station.isNotEmpty && district.isNotEmpty) {
      locationTag = '$station • $district';
    } else if (station.isNotEmpty) {
      locationTag = station;
    } else if (district.isNotEmpty) {
      locationTag = 'District: $district';
    } else {
      locationTag = 'State Jurisdiction Request';
    }

    return Container(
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
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => OfficerDetailsDialog.show(
            context,
            officerData: req,
            onApprove: _approve,
            onReject: _reject,
            isBusy: busy,
          ),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.navyMid.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        color: AppColors.navyDark,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            officerTitle,
                            style: GoogleFonts.poppins(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navyDark,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_rounded,
                                size: 13,
                                color: AppColors.lightSubText,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  locationTag,
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: AppColors.lightSubText,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.visibility_rounded,
                        size: 19,
                        color: AppColors.navyMid,
                      ),
                      tooltip: 'View Officer Registration Details',
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      onPressed: () => OfficerDetailsDialog.show(
                        context,
                        officerData: req,
                        onApprove: _approve,
                        onReject: _reject,
                        isBusy: busy,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.navyMid.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Pending',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navyMid,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: OutlinedButton.icon(
                          onPressed:
                              busy ? null : () => _reject(uid, officerTitle),
                          icon: const Icon(Icons.close_rounded, size: 16),
                          label: Text(
                            'Reject',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.dangerRed,
                            side: BorderSide(
                              color: AppColors.dangerRed.withValues(alpha: 0.4),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: FilledButton.icon(
                          onPressed:
                              busy ? null : () => _approve(uid, officerTitle),
                          icon: busy
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check_rounded, size: 16),
                          label: Text(
                            'Approve',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.successGreen,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.navyMid.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: AppColors.navyMid),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppColors.navyDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 13,
              color: AppColors.lightSubText,
            ),
          ),
        ],
      ),
    );
  }
}

class _AccessDeniedState extends StatelessWidget {
  const _AccessDeniedState({required this.designation});

  final String designation;

  @override
  Widget build(BuildContext context) {
    return _EmptyState(
      icon: Icons.lock_outline_rounded,
      title: 'Approvals not available',
      subtitle: designation.trim().isEmpty
          ? 'Your role cannot review registration requests.'
          : '$designation officers cannot review registration requests.',
    );
  }
}
