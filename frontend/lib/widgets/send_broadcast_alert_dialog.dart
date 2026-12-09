import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../screens/create_officers_screen.dart' show groupOfficersByRank;
import '../services/backend_case_service.dart';
import '../theme/app_theme.dart';
import '../utils/police_hierarchy_helper.dart';

/// Dialog to send State-wide / District-wide alerts & reminders.
class SendBroadcastAlertDialog extends StatefulWidget {
  const SendBroadcastAlertDialog({super.key});

  static Future<void> show(BuildContext context) async {
    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => const SendBroadcastAlertDialog(),
    );
  }

  @override
  State<SendBroadcastAlertDialog> createState() =>
      _SendBroadcastAlertDialogState();
}

class _SendBroadcastAlertDialogState extends State<SendBroadcastAlertDialog> {
  final _messageCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  String _alertType = 'Alert'; // Alert or Reminder
  bool _isSending = false;

  // Send Reminder from a Station Head: the officers and staff of their
  // station to choose from, and the ones chosen (by uid)
  List<Map<String, dynamic>> _recipients = [];
  final Set<String> _chosen = {};
  bool _loadingRecipients = false;
  bool _recipientsLoaded = false;
  String? _recipientsError;
  String? _pickError;

  @override
  void dispose() {
    _messageCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// A Station Head's reminder goes to officers they choose; the role
  /// decides, as on the server (a PI's rank alone doesn't make them district).
  bool _choosesRecipients(AuthProvider auth) =>
      _alertType == 'Reminder' &&
      PoliceHierarchyHelper.adminLevelOf(auth.designation, auth.roleId) ==
          AdminLevel.stationAdmin;

  void _pickReminder() {
    setState(() {
      _alertType = 'Reminder';
    });
    if (!_recipientsLoaded && !_loadingRecipients) _loadRecipients();
  }

  Future<void> _loadRecipients() async {
    setState(() {
      _loadingRecipients = true;
      _recipientsError = null;
    });
    try {
      final rows = await BackendCaseService().fetchBroadcastRecipients();
      if (!mounted) return;
      setState(() {
        _recipients = rows;
        _recipientsLoaded = true;
        _loadingRecipients = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingRecipients = false;
        _recipientsError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String _uidOf(Map<String, dynamic> o) => o['uid']?.toString() ?? '';

  Future<void> _sendBroadcast() async {
    final message = _messageCtrl.text.trim();
    if (message.isEmpty) return;
    final choose = _choosesRecipients(context.read<AuthProvider>());
    if (choose && _chosen.isEmpty) {
      setState(() {
        _pickError = 'Choose at least one officer.';
      });
      return;
    }

    setState(() => _isSending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final scope = await BackendCaseService().sendBroadcast(
        type: _alertType,
        message: message,
        recipientUids: choose ? (_chosen.toList()..sort()) : null,
      );
      if (!mounted) return;
      Navigator.pop(context);
      final n = _chosen.length;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            choose
                ? 'Reminder sent to $n ${n == 1 ? 'officer' : 'officers'}.'
                : scope.isNotEmpty
                    ? '$scope $_alertType sent to all officers in your jurisdiction.'
                    : 'Broadcast $_alertType sent.',
          ),
          backgroundColor: AppColors.successGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Failed to send broadcast: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    // The area the server broadcasts to comes from the role, not the rank
    final scopeLabel = switch (
        PoliceHierarchyHelper.adminLevelOf(auth.designation, auth.roleId)) {
      AdminLevel.stateAdmin => 'STATE-WIDE BROADCAST (ALL DISTRICTS)',
      AdminLevel.districtAdmin => 'DISTRICT-WIDE BROADCAST',
      AdminLevel.divisionAdmin => 'DIVISION-WIDE BROADCAST',
      _ => 'STATION REMINDER',
    };

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.navyDark.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.campaign_rounded,
                      color: AppColors.navyDark,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dispatch Broadcast / Alert',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navyDark,
                          ),
                        ),
                        Text(
                          scopeLabel,
                          style: GoogleFonts.poppins(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                            color: AppColors.lightSubText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.navyDark,
                    ),
                  ),
                ],
              ),
              const Divider(height: 20),

              // Type Selector (Responsive pill buttons, 50/50 flex)
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() => _alertType = 'Alert'),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(
                          vertical: 9,
                          horizontal: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _alertType == 'Alert'
                              ? AppColors.navyDark
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _alertType == 'Alert'
                                ? AppColors.navyDark
                                : AppColors.lightBorder,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_alertType == 'Alert') ...[
                              const Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Flexible(
                              child: Text(
                                'Broadcast Alert',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _alertType == 'Alert'
                                      ? Colors.white
                                      : AppColors.navyDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: _pickReminder,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(
                          vertical: 9,
                          horizontal: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _alertType == 'Reminder'
                              ? AppColors.navyDark
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _alertType == 'Reminder'
                                ? AppColors.navyDark
                                : AppColors.lightBorder,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_alertType == 'Reminder') ...[
                              const Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Flexible(
                              child: Text(
                                'Send Reminder',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _alertType == 'Reminder'
                                      ? Colors.white
                                      : AppColors.navyDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (_choosesRecipients(auth)) ...[
                _recipientPicker(),
                const SizedBox(height: 10),
              ],

              // Message Area
              TextFormField(
                controller: _messageCtrl,
                // Short while the officer list is shown, so it all fits
                maxLines: _choosesRecipients(auth) ? 2 : 4,
                decoration: InputDecoration(
                  hintText:
                      'Type official directive, emergency alert or pending case reminder...',
                  hintStyle: const TextStyle(
                    fontSize: 13,
                    color: AppColors.lightSubText,
                  ),
                  filled: true,
                  fillColor: AppColors.lightBg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.lightBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.lightBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.navyDark,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              SizedBox(height: _choosesRecipients(auth) ? 12 : 20),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navyDark,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    elevation: 0,
                  ),
                  onPressed: _isSending ? null : _sendBroadcast,
                  icon: const Icon(
                    Icons.send_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  label: Text(
                    _isSending
                        ? 'Dispatching...'
                        : _choosesRecipients(auth)
                            ? 'Send Reminder'
                            : 'Dispatch Broadcast',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Send to: officers and staff of the station ──

  static const _blueBg = Color(0xFFE6F1FB);
  static const _blueInk = Color(0xFF0C447C);
  static const _line = Color(0xFFE2E8F0);

  /// Send to: one fixed box (chosen officers, search, All officers and
  /// staff) over the officer list, which is the only part that scrolls.
  Widget _recipientPicker() {
    final all = _recipients.isNotEmpty && _chosen.length == _recipients.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
            child: Text.rich(
              const TextSpan(children: [
                TextSpan(
                    text: 'Send to',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                TextSpan(
                    text: ' · your station',
                    style: TextStyle(color: AppColors.lightSubText)),
              ]),
              style:
                  GoogleFonts.poppins(fontSize: 12, color: AppColors.navyDark),
            ),
          ),
          if (_recipients.isNotEmpty)
            Text('${_chosen.length} of ${_recipients.length} selected',
                style: GoogleFonts.poppins(
                    fontSize: 11, color: AppColors.lightSubText)),
        ]),
        const SizedBox(height: 5),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _pickError != null
                  ? AppColors.dangerRed
                  : const Color(0xFFCBD5E1),
              width: _pickError != null ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: _recipientBox(all),
        ),
        if (_pickError != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_pickError!,
                style: GoogleFonts.poppins(
                    fontSize: 11.5, color: AppColors.dangerRed)),
          ),
      ],
    );
  }

  Widget _chip(String text, {VoidCallback? onRemove}) => Container(
        padding: EdgeInsets.only(
            left: 9, right: onRemove == null ? 9 : 4, top: 2, bottom: 2),
        decoration: BoxDecoration(
            color: _blueBg, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(fontSize: 12, color: _blueInk)),
          ),
          if (onRemove != null)
            InkWell(
              onTap: onRemove,
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(Icons.close_rounded, size: 13, color: _blueInk),
              ),
            ),
        ]),
      );

  /// Up to 3 chosen officers by name, then two names and "+N more"
  List<Widget> _chips(bool all) {
    if (_chosen.isEmpty) {
      return [
        Text('Choose officers and staff',
            style: GoogleFonts.poppins(
                fontSize: 13, color: AppColors.lightSubText))
      ];
    }
    if (all) {
      return [
        _chip('All officers and staff (${_recipients.length})',
            onRemove: () => setState(_chosen.clear))
      ];
    }
    final names = {
      for (final o in _recipients) _uidOf(o): o['name']?.toString() ?? ''
    };
    final chosen = _recipients.map(_uidOf).where(_chosen.contains).toList();
    final shown = chosen.length > 3 ? chosen.take(2) : chosen;
    return [
      for (final uid in shown)
        _chip(names[uid]?.isNotEmpty == true ? names[uid]! : uid,
            onRemove: () => setState(() => _chosen.remove(uid))),
      if (chosen.length > 3) _chip('+${chosen.length - 2} more'),
    ];
  }

  Widget _recipientBox(bool all) {
    // The list's height: about five officers, less on a short screen so the
    // dialog still fits without scrolling
    final listHeight =
        (MediaQuery.of(context).size.height - 500).clamp(96.0, 190.0);
    Widget note(String text, {Widget? action}) => SizedBox(
          height: listHeight,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(text,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: AppColors.lightSubText)),
                if (action != null) action,
              ]),
            ),
          ),
        );

    if (_loadingRecipients) {
      return SizedBox(
        height: listHeight,
        child: const Center(
            child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    if (_recipientsError != null) {
      return note(_recipientsError!,
          action: TextButton(
              onPressed: _loadRecipients, child: const Text('Try again')));
    }
    if (_recipients.isEmpty) {
      return note('Your station has no active officers yet.');
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final shown = q.isEmpty
        ? _recipients
        : _recipients.where((o) {
            final text =
                '${o['name'] ?? ''} ${o['designation'] ?? ''} ${o['badge_number'] ?? ''}'
                    .toLowerCase();
            return text.contains(q);
          }).toList();

    final groups = [
      for (final g in groupOfficersByRank(shown))
        SliverMainAxisGroup(slivers: [
          // The rank stays at the top while its officers scroll under it
          PinnedHeaderSliver(
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
              child: Text(g.key,
                  style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.lightSubText)),
            ),
          ),
          SliverList.list(children: [
            for (final o in g.value) _officerRow(o),
          ]),
        ]),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Wrap(spacing: 6, runSpacing: 6, children: _chips(all)),
        ),
        const Divider(height: 1, color: _line),
        TextField(
          controller: _searchCtrl,
          onChanged: (_) => setState(() {}),
          style: GoogleFonts.poppins(fontSize: 13),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            prefixIconConstraints:
                const BoxConstraints(minWidth: 36, minHeight: 34),
            hintText: 'Search name, rank or buckle no.',
            hintStyle: GoogleFonts.poppins(
                fontSize: 12.5, color: AppColors.lightSubText),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 9),
          ),
        ),
        const Divider(height: 1, color: _line),
        _pickRow(
          key: const ValueKey('pick-all'),
          checked: all,
          title: 'All officers and staff',
          bold: true,
          trailing: '${_recipients.length} active',
          onTap: () => setState(() {
            if (all) {
              _chosen.clear();
            } else {
              _chosen.addAll(_recipients.map(_uidOf));
            }
            _pickError = null;
          }),
        ),
        const Divider(height: 1, color: _line),
        // The only part of the dialog that scrolls
        groups.isEmpty
            ? note('No officer matches "${_searchCtrl.text.trim()}".')
            : SizedBox(
                key: const ValueKey('officer-list'),
                height: listHeight,
                child: Scrollbar(
                  child: CustomScrollView(slivers: groups),
                ),
              ),
      ],
    );
  }

  Widget _officerRow(Map<String, dynamic> o) {
    final uid = _uidOf(o);
    final buckle = o['badge_number']?.toString() ?? '';
    return _pickRow(
      key: ValueKey('pick-$uid'),
      checked: _chosen.contains(uid),
      title: o['name']?.toString() ?? uid,
      rank: o['designation']?.toString() ?? '',
      trailing: buckle.isEmpty ? '' : 'Buckle $buckle',
      onTap: () => setState(() {
        _chosen.contains(uid) ? _chosen.remove(uid) : _chosen.add(uid);
        _pickError = null;
      }),
    );
  }

  Widget _pickRow({
    required Key key,
    required bool checked,
    required String title,
    required VoidCallback onTap,
    String rank = '',
    String trailing = '',
    bool bold = false,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: checked ? AppColors.navyDark : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                  color:
                      checked ? AppColors.navyDark : const Color(0xFF94A3B8)),
            ),
            child: checked
                ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
                    color: AppColors.navyDark)),
          ),
          if (rank.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(4)),
              child: Text(rank,
                  style: GoogleFonts.poppins(
                      fontSize: 11, color: AppColors.lightSubText)),
            ),
          if (trailing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(trailing,
                  style: GoogleFonts.poppins(
                      fontSize: 11, color: AppColors.lightSubText)),
            ),
        ]),
      ),
    );
  }
}
