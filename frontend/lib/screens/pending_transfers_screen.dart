import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/transfer_request_model.dart';
import '../providers/auth_provider.dart';
import '../services/transfer_request_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_constants.dart';
import '../widgets/modern_page_shell.dart';

/// Approver queue: PI/API for junior transfers; SP/CP for PI/API/Sr. PI transfers.
class PendingTransfersScreen extends StatefulWidget {
  const PendingTransfersScreen({super.key});

  @override
  State<PendingTransfersScreen> createState() => _PendingTransfersScreenState();
}

class _PendingTransfersScreenState extends State<PendingTransfersScreen> {
  final _service = TransferRequestService();
  List<TransferRequest> _pending = [];
  bool _loading = true;
  String? _processingId;
  String _action = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    setState(() => _loading = true);
    try {
      final list = await _service.getPendingForApprover(
        homeStationName: auth.homeStationName,
        district: auth.district,
        approverDesignation: auth.designation,
      );
      if (!mounted) return;
      setState(() {
        _pending = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _snack('Failed to load pending transfers.', AppColors.dangerRed);
    }
  }

  void _snack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.poppins()),
        backgroundColor: color,
      ),
    );
  }

  Future<void> _approve(TransferRequest request) async {
    if (request.toStationName.trim().isEmpty &&
        request.toDistrict.trim().isEmpty) {
      _snack(
        'This request is missing destination details and cannot be approved.',
        AppColors.warningOrange,
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    setState(() {
      _processingId = request.id;
      _action = 'approve';
    });
    try {
      await _service.approveTransfer(request: request, approverUid: auth.uid);
      if (!mounted) return;
      _snack(
        'Transfer approved. Officer posting updated in place.',
        AppColors.successGreen,
      );
      await _load();
    } catch (e) {
      debugPrint('approve failed: $e');
      if (!mounted) return;
      _snack(
        'Approval failed. Check your connection or permissions.',
        AppColors.dangerRed,
      );
    } finally {
      if (mounted) {
        setState(() {
          _processingId = null;
          _action = '';
        });
      }
    }
  }

  Future<void> _reject(TransferRequest request) async {
    final auth = context.read<AuthProvider>();
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Reject transfer?',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Reason (optional)',
            hintText: 'Brief reason for rejection',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;

    setState(() {
      _processingId = request.id;
      _action = 'reject';
    });
    try {
      await _service.rejectTransfer(
        requestId: request.id,
        approverUid: auth.uid,
        rejectionReason: reason,
      );
      if (!mounted) return;
      _snack('Transfer request rejected.', AppColors.warningOrange);
      await _load();
    } catch (e) {
      debugPrint('reject failed: $e');
      if (!mounted) return;
      _snack('Rejection failed.', AppColors.dangerRed);
    } finally {
      if (mounted) {
        setState(() {
          _processingId = null;
          _action = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isApprover = TransferRequestRoles.canApproveTransfers(
      auth.designation,
    );
    final isSenior = SeniorOfficerRoles.canSwitchLocation(auth.designation);
    final title = isSenior ? 'Pending PI Transfers' : 'Pending Transfers';
    final emptyMessage = isSenior
        ? 'No pending PI/API/Sr. PI transfer requests for your jurisdiction.'
        : 'No pending junior transfer requests for incoming transfers to your station or district.';
    final deniedMessage = isSenior
        ? 'Only SP/CP or other senior officers with multi-location access can review PI transfer requests.'
        : 'Only PI or API officers can review junior transfer requests.';

    return ModernPageShell(
      title: title,
      heroTitle: title,
      heroSubtitle: isSenior
          ? 'Review and approve PI, API, and Sr. PI transfer requests in your jurisdiction'
          : 'Review and approve incoming junior transfer requests for your station',
      heroIcon: Icons.pending_actions_rounded,
      appBarActions: [
        if (isApprover)
          IconButton(
            tooltip: 'Refresh transfers',
            onPressed: _loading ? null : _load,
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppColors.navyDark,
            ),
          ),
      ],
      heroTrailing: isApprover && !_loading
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
                '${_pending.length} Pending',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            )
          : null,
      child: !isApprover
          ? _buildStatusCard(
              icon: Icons.lock_outline_rounded,
              title: 'Access Restricted',
              message: deniedMessage,
            )
          : _loading
              ? Container(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Center(
                    child: CircularProgressIndicator(color: AppColors.navyMid),
                  ),
                )
              : _pending.isEmpty
                  ? _buildStatusCard(
                      icon: Icons.check_circle_outline_rounded,
                      title: 'No Pending Transfers',
                      message: emptyMessage,
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 720;
                        if (!isWide) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: _pending
                                .map(
                                  (req) => Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: _buildCard(req),
                                  ),
                                )
                                .toList(),
                          );
                        }

                        final rows = <Widget>[];
                        for (var i = 0; i < _pending.length; i += 2) {
                          final left = _buildCard(_pending[i]);
                          final right = i + 1 < _pending.length
                              ? _buildCard(_pending[i + 1])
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

  Widget _buildCard(TransferRequest req) {
    final busy = _processingId == req.id;
    return _RequestCard(
      request: req,
      busy: busy,
      action: _action,
      onApprove: () => _approve(req),
      onReject: () => _reject(req),
    );
  }

  Widget _buildStatusCard({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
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
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              color: AppColors.lightSubText,
              fontSize: 13,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.busy,
    required this.action,
    required this.onApprove,
    required this.onReject,
  });

  final TransferRequest request;
  final bool busy;
  final String action;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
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
                      request.requestedByName,
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navyDark,
                      ),
                    ),
                    Text(
                      request.requestedByEmail,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppColors.lightSubText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 12),
          _row('Current station', request.fromStationName),
          _row('Current rank', request.fromDesignation),
          _row('From district', request.fromDistrict),
          const Divider(height: 20, color: Color(0xFFE2E8F0)),
          _row('Target station', request.toStationName),
          _row('Target rank', request.toDesignation),
          _row('Target district', request.toDistrict),
          _row('Unit type', request.toUnitType),
          if (request.requesterNote.isNotEmpty)
            _row('Note', request.requesterNote),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: OutlinedButton(
                    onPressed: busy ? null : onReject,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.dangerRed,
                      side: BorderSide(
                        color: AppColors.dangerRed.withValues(alpha: 0.4),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: busy && action == 'reject'
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            'Reject',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: FilledButton(
                    onPressed: busy ? null : onApprove,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.navyMid,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: busy && action == 'approve'
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'Approve',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: AppColors.lightSubText,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isNotEmpty ? value : '—',
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.navyDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
