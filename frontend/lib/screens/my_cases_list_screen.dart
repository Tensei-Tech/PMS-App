// lib/screens/my_cases_list_screen.dart
// My Cases -> a module card (Form I-V, A.D., N.C. ...): only the officer's
// own cases of that module, the same ones the card counted. The whole
// station's cases stay on Home.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../modules/core/models/base_record.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/view_case_card.dart';

enum MyCasesStatusFilter { all, pending, disposed }

class MyCasesListScreen extends StatefulWidget {
  final String title;
  final List<ModuleRecord> records;

  const MyCasesListScreen({
    super.key,
    required this.title,
    required this.records,
  });

  /// Statuses that count as Disposed; everything else is Pending.
  static const Set<String> disposedStatuses = {
    'disposal',
    'disposed',
    'closed',
    'resolved',
  };

  static bool isDisposed(ModuleRecord r) =>
      disposedStatuses.contains(r.status.trim().toLowerCase());

  static List<ModuleRecord> filtered(
      List<ModuleRecord> records, MyCasesStatusFilter filter) {
    final list = records.where((r) {
      switch (filter) {
        case MyCasesStatusFilter.all:
          return true;
        case MyCasesStatusFilter.pending:
          return !isDisposed(r);
        case MyCasesStatusFilter.disposed:
          return isDisposed(r);
      }
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  State<MyCasesListScreen> createState() => _MyCasesListScreenState();
}

class _MyCasesListScreenState extends State<MyCasesListScreen> {
  static const _navy = AppColors.navyMid;
  static const _ink = AppColors.navyDark;
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);

  MyCasesStatusFilter _filter = MyCasesStatusFilter.all;

  TextStyle _font(double size,
          {FontWeight weight = FontWeight.w400, Color color = _ink}) =>
      GoogleFonts.poppins(fontSize: size, fontWeight: weight, color: color);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final station =
        auth.activeStation.isNotEmpty ? auth.activeStation : auth.stationName;
    final total = widget.records.length;
    final shown = MyCasesListScreen.filtered(widget.records, _filter);

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: _ink, size: 19),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: _font(16, weight: FontWeight.w700)),
            Text(station.isNotEmpty ? 'My cases · $station' : 'My cases',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _font(11.5, color: _muted)),
          ],
        ),
        actions: [
          Center(
            child: Container(
              key: const ValueKey('my-cases-count'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              decoration: BoxDecoration(
                  color: _navy, borderRadius: BorderRadius.circular(12)),
              child: Text(total == 1 ? '1 case' : '$total cases',
                  style:
                      _font(12, weight: FontWeight.w600, color: Colors.white)),
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildBar(),
                const SizedBox(height: 12),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Text(
                        total == 0
                            ? 'You have no ${widget.title} cases yet.'
                            : 'None of your cases match this filter.',
                        textAlign: TextAlign.center,
                        style: _font(13, color: _muted)),
                  ),
                for (final r in shown)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildRow(r, auth.uid),
                  ),
                const SizedBox(height: 8),
                Text(
                    'Station cases by other officers are not shown here. '
                    'Open ${widget.title} from Home to see the whole station.',
                    textAlign: TextAlign.center,
                    style: _font(12, color: _muted)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBar() {
    Widget chip(String label, MyCasesStatusFilter f) {
      final on = _filter == f;
      return ChoiceChip(
        key: ValueKey('my-cases-filter-${f.name}'),
        label: Text(label),
        selected: on,
        showCheckmark: false,
        onSelected: (_) => setState(() => _filter = f),
        labelStyle:
            _font(12, weight: FontWeight.w500, color: on ? Colors.white : _ink),
        selectedColor: _navy,
        backgroundColor: Colors.white,
        side: BorderSide(color: on ? _navy : const Color(0xFFCBD5E1)),
        shape: const StadiumBorder(),
        visualDensity: VisualDensity.compact,
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
              color: const Color(0xFFE8EAF6),
              borderRadius: BorderRadius.circular(14)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.how_to_reg_rounded, size: 15, color: _navy),
              const SizedBox(width: 6),
              Text('Showing: only your cases',
                  style: _font(12, weight: FontWeight.w500, color: _navy)),
            ],
          ),
        ),
        Wrap(
          spacing: 6,
          children: [
            chip('All', MyCasesStatusFilter.all),
            chip('Pending', MyCasesStatusFilter.pending),
            chip('Disposed', MyCasesStatusFilter.disposed),
          ],
        ),
      ],
    );
  }

  Widget _buildRow(ModuleRecord r, String uid) {
    final disposed = MyCasesListScreen.isDisposed(r);
    final name = (r.subCategory ?? '').trim().isNotEmpty
        ? r.subCategory!.trim()
        : r.title.trim();
    final heading = [
      if (name.isNotEmpty) name,
      if (r.caseNumber.trim().isNotEmpty) r.caseNumber.trim(),
    ].join(' · ');
    final mine = uid.isNotEmpty && r.createdBy.trim() == uid;
    final details = [
      mine ? 'Registered by you' : 'You are the IO',
      DateFormat('dd MMM yyyy').format(r.createdAt),
      if (r.assignedOfficer.trim().isNotEmpty)
        'IO: ${r.assignedOfficer.trim()}',
    ].join(' · ');

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openCaseDetail(context, r),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                    color: _navy, borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.folder_open_rounded,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(heading.isNotEmpty ? heading : 'Case',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _font(14, weight: FontWeight.w600)),
                    Text(details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _font(12, color: _muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: disposed
                      ? const Color(0xFFE8F5E9)
                      : const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(disposed ? 'Disposed' : 'Pending',
                    style: _font(11,
                        weight: FontWeight.w600,
                        color: disposed
                            ? const Color(0xFF2E7D32)
                            : const Color(0xFFE65100))),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
            ],
          ),
        ),
      ),
    );
  }
}
