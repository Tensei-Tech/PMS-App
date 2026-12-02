// lib/widgets/itsso_cases_table.dart
// ITSSO (POCSO) cases table (Sr. No., CR No., Section/Act, Charge Sheet / CC
// No., IO Name, Status, Action with Remind to IO). Shared by the Case Wise tab
// and the Time Wise / IO Wise drill-down lists so they show the same fields.

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/excel_export_helper.dart';
import 'app_error_popup.dart';
import 'app_success_popup.dart';

class ItssoCasesTable extends StatefulWidget {
  final List<dynamic> cases;
  final Future<void> Function() onRefresh;

  const ItssoCasesTable({
    super.key,
    required this.cases,
    required this.onRefresh,
  });

  /// Column titles, in order (also used by the Excel / PDF exports).
  static const columns = [
    'Sr. No.',
    'CR No.',
    'Section/Act',
    'Charge Sheet / CC No.',
    'IO Name',
    'Status',
    'Action',
  ];

  static bool isChargesheeted(Map<String, dynamic> c) =>
      c['itsso_status_color']?.toString().toLowerCase() == 'green' ||
      c['itsso_status']?.toString().toLowerCase() == 'chargesheeted';

  static Map<String, dynamic> asMap(dynamic e) =>
      e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e as Map);

  static String sectionAct(Map<String, dynamic> item) {
    final direct = item['section_act']?.toString().trim();
    if (direct != null && direct.isNotEmpty && direct != '—' && direct != '-') {
      return direct;
    }
    final ef = item['extra_fields'];
    if (ef is Map) {
      final act = ef['section_act'] ??
          ef['section'] ??
          ef['act_section'] ??
          ef['acts_sections'] ??
          ef['act'] ??
          ef['sections'];
      if (act != null && act.toString().trim().isNotEmpty) {
        return ExcelExportHelper.formatSectionAct(act);
      }
    }
    final title = (item['title'] ??
            item['description'] ??
            item['head'] ??
            item['sub_category'] ??
            '')
        .toString()
        .trim();
    if (title.isNotEmpty && title.toLowerCase() != 'pocso') return title;
    return '—';
  }

  static String chargeSheetInfo(Map<String, dynamic> item) {
    final cs = item['charge_sheet_date']?.toString().trim();
    if (cs != null &&
        cs.isNotEmpty &&
        cs != 'Pending' &&
        cs != '—' &&
        cs != '-') {
      return cs;
    }
    final ef = item['extra_fields'];
    if (ef is Map) {
      final csNo = ef['charge_sheet_number'] ??
          ef['charge_sheet_no'] ??
          ef['cc_st_number'] ??
          ef['ccStNumber'];
      if (csNo != null && csNo.toString().trim().isNotEmpty) {
        return csNo.toString();
      }
      final csDate =
          ef['charge_sheet_date'] ?? ef['chargeSheetDate'] ?? ef['cs_date'];
      if (csDate != null && csDate.toString().trim().isNotEmpty) {
        return csDate.toString().split('T')[0];
      }
    }
    return 'Pending';
  }

  @override
  State<ItssoCasesTable> createState() => _ItssoCasesTableState();
}

class _ItssoCasesTableState extends State<ItssoCasesTable> {
  final Set<String> _remindedCaseIds = {};
  final Set<String> _sendingCaseIds = {};

  String get baseUrl => ApiConfig.baseUrl;

  Future<void> _sendReminder(
    Map<String, dynamic> c,
    String crNo,
    String ioName,
  ) async {
    final caseId = (c['id'] ?? '').toString();
    if (caseId.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.notifications_active_rounded,
                  color: Color(0xFFEF4444), size: 20),
            ),
            const SizedBox(width: 10),
            Text(
              'Remind to IO',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.navyDark,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Send a supervisory reminder to the Investigating Officer to enter the Charge Sheet Number for this POCSO case?',
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: AppColors.navyDark,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF6F8FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CR No: $crNo',
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navyDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Assigned IO: $ioName',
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
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.poppins(color: AppColors.lightSubText),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Send Reminder',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() {
      _sendingCaseIds.add(caseId);
    });

    try {
      await ApiService().post(
        '$baseUrl/itsso/cases/$caseId/action/',
        body: {},
      );
      if (mounted) {
        setState(() {
          _sendingCaseIds.remove(caseId);
          _remindedCaseIds.add(caseId);
        });
        AppSuccessPopup.show(
          context,
          title: 'Reminder Sent',
          message: "Reminder sent to IO for case $crNo",
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _sendingCaseIds.remove(caseId);
        });
        AppErrorPopup.show(
          context,
          title: 'Error',
          message: 'Failed to send reminder: $e',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Set<String> remindedSet = _remindedCaseIds;
    final Set<String> sendingSet = _sendingCaseIds;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      color: AppColors.navyMid,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const double cellFontSize = 11.5;
          const double headerFontSize = 11.5;

          final isNarrow = constraints.maxWidth < 750;
          final cardPadding = isNarrow ? 10.0 : 16.0;
          final availableWidth = constraints.maxWidth - (cardPadding * 2);
          final double tableWidth;
          final Map<int, TableColumnWidth> columnWidths;

          if (isNarrow) {
            tableWidth = math.max(availableWidth, 810.0);
            columnWidths = const <int, TableColumnWidth>{
              0: FixedColumnWidth(50),
              1: FixedColumnWidth(100),
              2: FixedColumnWidth(120),
              3: FixedColumnWidth(135),
              4: FixedColumnWidth(140),
              5: FixedColumnWidth(135),
              6: FixedColumnWidth(130),
            };
          } else {
            tableWidth = math.max(availableWidth, 900.0);
            columnWidths = const <int, TableColumnWidth>{
              0: FixedColumnWidth(65),
              1: FlexColumnWidth(1.1),
              2: FlexColumnWidth(1.3),
              3: FlexColumnWidth(1.4),
              4: FlexColumnWidth(1.5),
              5: FlexColumnWidth(1.2),
              6: FlexColumnWidth(1.3),
            };
          }

          Widget headerCell(String s) => Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                color: AppColors.navyDark,
                alignment: Alignment.center,
                child: Text(
                  s,
                  textAlign: TextAlign.center,
                  softWrap: true,
                  style: GoogleFonts.poppins(
                    fontSize: headerFontSize,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.15,
                  ),
                ),
              );

          Widget dataCell(Widget child, {Alignment align = Alignment.center}) =>
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                alignment: align,
                child: child,
              );

          Widget textCell(String s, {Alignment align = Alignment.center}) =>
              dataCell(
                Text(
                  s.isEmpty ? '—' : s,
                  textAlign: align == Alignment.center
                      ? TextAlign.center
                      : TextAlign.left,
                  softWrap: true,
                  overflow: TextOverflow.visible,
                  style: GoogleFonts.poppins(
                    fontSize: cellFontSize,
                    fontWeight: FontWeight.w500,
                    color: AppColors.lightText,
                    height: 1.15,
                  ),
                ),
                align: align,
              );

          final headers = <Widget>[
            for (final h in ItssoCasesTable.columns) headerCell(h),
          ];

          TableRow rowFor(int idx, Map<String, dynamic> c) {
            final bg = idx.isEven ? Colors.white : const Color(0xFFF8FAFD);
            final caseId = (c['id'] ?? '').toString();
            final srNo = c['sr_no']?.toString() ?? '${idx + 1}';
            final crNo = (c['case_number'] ?? '—').toString();
            final secAct = ItssoCasesTable.sectionAct(c);
            final csInfo = ItssoCasesTable.chargeSheetInfo(c);
            final io = (c['assigned_officer'] ?? 'Unassigned').toString();
            final isGreen = c['itsso_status_color']?.toString().toLowerCase() ==
                    'green' ||
                c['itsso_status']?.toString().toLowerCase() == 'chargesheeted';
            final statusText = c['itsso_status']?.toString() ??
                (isGreen ? 'Chargesheeted' : 'Pending');

            final isReminded = remindedSet.contains(caseId);
            final isSending = sendingSet.contains(caseId);
            final actionRequired = (c['action_required'] == true) && !isGreen;

            Widget actionWidget;
            if (isGreen) {
              actionWidget = textCell('—');
            } else if (isReminded) {
              actionWidget = Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFDEF7EC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF31C48D)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check_circle_rounded,
                        size: 13, color: Color(0xFF0E9F6E)),
                    const SizedBox(width: 4),
                    Text(
                      'Reminded',
                      style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0E9F6E),
                      ),
                    ),
                  ],
                ),
              );
            } else if (actionRequired) {
              actionWidget = ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: const Size(85, 28),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 0,
                ),
                icon: isSending
                    ? const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.notifications_active_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                label: Text(
                  isSending ? 'Sending...' : 'Remind to IO',
                  style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                onPressed: isSending ? null : () => _sendReminder(c, crNo, io),
              );
            } else {
              actionWidget = textCell('—');
            }

            final statusWidget = Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isGreen
                    ? const Color(0xFF10B981).withValues(alpha: 0.15)
                    : const Color(0xFFEF4444).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isGreen
                      ? const Color(0xFF10B981).withValues(alpha: 0.4)
                      : const Color(0xFFEF4444).withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                statusText,
                maxLines: 1,
                softWrap: false,
                style: GoogleFonts.poppins(
                  color: isGreen
                      ? const Color(0xFF047857)
                      : const Color(0xFFB91C1C),
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            );

            return TableRow(
              decoration: BoxDecoration(color: bg),
              children: [
                textCell(srNo),
                textCell(crNo),
                textCell(secAct),
                textCell(csInfo),
                textCell(io),
                dataCell(statusWidget),
                dataCell(actionWidget),
              ],
            );
          }

          final headerTable = Container(
            decoration: const BoxDecoration(color: AppColors.navyDark),
            child: Table(
              columnWidths: columnWidths,
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: const TableBorder(
                verticalInside: BorderSide(color: Color(0xFFE2E8F0), width: 1),
                bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1),
              ),
              children: [
                TableRow(
                  decoration: const BoxDecoration(color: AppColors.navyDark),
                  children: headers,
                ),
              ],
            ),
          );

          final bodyTable = Container(
            decoration: const BoxDecoration(color: Colors.white),
            child: Table(
              columnWidths: columnWidths,
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: const TableBorder(
                horizontalInside:
                    BorderSide(color: Color(0xFFEDF2F7), width: 1),
                verticalInside: BorderSide(color: Color(0xFFEDF2F7), width: 1),
              ),
              children: [
                for (var i = 0; i < widget.cases.length; i++)
                  rowFor(
                    i,
                    widget.cases[i] is Map<String, dynamic>
                        ? widget.cases[i] as Map<String, dynamic>
                        : Map<String, dynamic>.from(widget.cases[i] as Map),
                  ),
              ],
            ),
          );

          return SingleChildScrollView(
            scrollDirection: Axis.vertical,
            padding: const EdgeInsets.only(bottom: 24),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              padding: EdgeInsets.all(cardPadding),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: tableWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          headerTable,
                          bodyTable,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
