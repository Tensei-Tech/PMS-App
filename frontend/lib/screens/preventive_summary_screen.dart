// The Preventive tab's Summary: the same layout as the NAFIS summary (title,
// total, Excel, PDF, table). Every text and column comes from the database
// (module_settings preventive / config -> summary).

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';

import '../modules/core/models/base_record.dart';
import '../services/preventive_service.dart';
import '../theme/app_theme.dart';
import '../utils/dynamic_map_pdf.dart';
import '../utils/excel_export_helper.dart';
import '../utils/pdf_unicode_fonts.dart';
import '../utils/preventive_row.dart';

/// The database's columns without the action column (not part of Excel / PDF).
List<Map<String, dynamic>> _exportColumns() => PreventiveService()
    .summaryColumns
    .where((c) => c['key'] != 'remind')
    .toList();

/// One map per case, keyed by the column keys of the summary.
List<Map<String, dynamic>> preventiveSummaryRows(List<ModuleRecord> records) {
  final service = PreventiveService();
  return [
    for (var i = 0; i < records.length; i++)
      {
        'id': records[i].id,
        'sr_no': '${i + 1}',
        ...preventiveRowValues(records[i]),
        'status':
            service.statusLabel(records[i].id) ?? records[i].status.toString(),
      }
  ];
}

/// Download the summary as an Excel (CSV) file.
Future<void> exportPreventiveExcel(List<ModuleRecord> records) async {
  final service = PreventiveService();
  await service.loadStatuses(records.map((r) => r.id).toList());
  final columns = _exportColumns();
  ExcelExportHelper.exportTableToExcel(
    headers: [for (final c in columns) c['label']?.toString() ?? ''],
    rows: [
      for (final row in preventiveSummaryRows(records))
        [for (final c in columns) row[c['key']]?.toString() ?? '']
    ],
    filename: service.summaryText('excel_file'),
  );
}

class PreventiveSummaryScreen extends StatefulWidget {
  const PreventiveSummaryScreen({super.key, required this.records});

  final List<ModuleRecord> records;

  @override
  State<PreventiveSummaryScreen> createState() =>
      _PreventiveSummaryScreenState();
}

class _PreventiveSummaryScreenState extends State<PreventiveSummaryScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    PreventiveService()
        .loadStatuses(widget.records.map((r) => r.id).toList())
        .then((_) {
      if (mounted) setState(() => _loading = false);
    });
  }

  Future<void> _exportPdf() async {
    final service = PreventiveService();
    final columns = _exportColumns();
    final theme = await PdfUnicodeFonts.openSansTheme();
    final doc = DynamicMapPdf.buildLandscapeDataTableDocument(
      theme: theme,
      title: service.summaryText('title'),
      pageLabel: service.summaryText('pdf_page'),
      rows: preventiveSummaryRows(widget.records),
      columnOrder: [for (final c in columns) c['key'].toString()],
      columnLabels: {
        for (final c in columns)
          c['key'].toString(): c['label']?.toString() ?? ''
      },
    );
    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: service.summaryText('pdf_file'),
    );
  }

  Widget _headerButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = PreventiveService();
    final records = widget.records;
    final anyRows = records.isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FF),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isMobile = constraints.maxWidth < 620;

            final backButton = InkWell(
              onTap: () => Navigator.pop(context),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.lightBorder),
                ),
                child: const Icon(Icons.arrow_back_rounded,
                    color: AppColors.navyDark, size: 20),
              ),
            );

            final title = Text(
              service.summaryText('title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: isMobile ? 15.5 : 18,
                fontWeight: FontWeight.w700,
                color: AppColors.navyDark,
              ),
            );

            final totalBadge = Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.navyMid.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                service
                    .summaryText('total')
                    .replaceAll('{count}', '${records.length}'),
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyMid,
                ),
              ),
            );

            final excelButton = _headerButton(
              icon: Icons.table_chart_rounded,
              label: service.summaryText('excel'),
              color: const Color(0xFF107C41),
              onTap: anyRows ? () => exportPreventiveExcel(records) : null,
            );
            final pdfButton = _headerButton(
              icon: Icons.picture_as_pdf_rounded,
              label: service.summaryText('pdf'),
              color: AppColors.navyMid,
              onTap: anyRows ? _exportPdf : null,
            );

            final header = isMobile
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        backButton,
                        const SizedBox(width: 10),
                        Expanded(child: title),
                        const SizedBox(width: 8),
                        totalBadge,
                      ]),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          excelButton,
                          const SizedBox(width: 8),
                          pdfButton,
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      backButton,
                      const SizedBox(width: 14),
                      Expanded(
                        child: Row(children: [
                          Flexible(child: title),
                          const SizedBox(width: 10),
                          totalBadge,
                        ]),
                      ),
                      excelButton,
                      const SizedBox(width: 8),
                      pdfButton,
                    ],
                  );

            return Padding(
              padding: EdgeInsets.fromLTRB(
                isMobile ? 12 : 24,
                isMobile ? 12 : 20,
                isMobile ? 12 : 24,
                16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  const SizedBox(height: 16),
                  Expanded(
                    child: _loading
                        ? const Center(
                            child: CircularProgressIndicator(
                                color: AppColors.navyMid),
                          )
                        : !anyRows
                            ? Center(
                                child: Text(
                                  service.summaryText('empty'),
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.lightSubText,
                                  ),
                                ),
                              )
                            : Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                child: _SummaryTable(
                                  rows: preventiveSummaryRows(records),
                                ),
                              ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SummaryTable extends StatelessWidget {
  const _SummaryTable({required this.rows});

  final List<Map<String, dynamic>> rows;

  static const _red = Color(0xFFEF4444);
  static const _green = Color(0xFF22C55E);

  Widget _cell(String value, {bool center = false}) {
    final trimmed = value.trim();
    final dash = PreventiveService().text('empty_value');
    final isDash = trimmed.isEmpty || trimmed == '-' || trimmed == dash;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      alignment: center ? Alignment.center : Alignment.centerLeft,
      child: Text(
        isDash ? dash : trimmed,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.poppins(
          fontSize: 11.5,
          fontWeight: isDash ? FontWeight.w400 : FontWeight.w500,
          color: isDash ? const Color(0xFF94A3B8) : AppColors.navyDark,
          height: 1.15,
        ),
      ),
    );
  }

  Widget _pill(String label, Color color) => Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      );

  Future<void> _remind(BuildContext context, String caseId) async {
    final res = await PreventiveService().sendReminder(caseId);
    if (!context.mounted) return;
    final data = res.data is Map ? res.data as Map : const {};
    final message = res.isSuccess
        ? data['message']?.toString() ?? ''
        : (data['error']?.toString() ?? res.errorMessage ?? '');
    if (message.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.poppins()),
        backgroundColor:
            res.isSuccess ? AppColors.successGreen : AppColors.dangerRed,
      ),
    );
  }

  Widget _valueCell(
      BuildContext context, Map<String, dynamic> column, Map row) {
    final service = PreventiveService();
    final key = column['key']?.toString() ?? '';
    final id = row['id'].toString();
    final done = service.summaryDone(id);
    if (key == 'status') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: _pill(row[key]?.toString() ?? '', done ? _green : _red),
      );
    }
    if (key == 'remind') {
      if (done) return _cell('', center: true);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: InkWell(
            onTap: () => _remind(context, id),
            borderRadius: BorderRadius.circular(20),
            child: _pill(service.summaryText('remind'), _red),
          ),
        ),
      );
    }
    return _cell(row[key]?.toString() ?? '', center: column['center'] == true);
  }

  @override
  Widget build(BuildContext context) {
    final columns = PreventiveService().summaryColumns;
    if (columns.isEmpty) return const SizedBox.shrink();

    double fixed(Map<String, dynamic> c) =>
        (c['width'] as num?)?.toDouble() ?? 0;
    double flex(Map<String, dynamic> c) => (c['flex'] as num?)?.toDouble() ?? 1;
    // Narrow screens scroll sideways instead of squeezing the columns
    final minWidth = columns.fold<double>(
        0, (sum, c) => sum + (fixed(c) > 0 ? fixed(c) : flex(c) * 100));

    final widths = <int, TableColumnWidth>{
      for (var i = 0; i < columns.length; i++)
        i: fixed(columns[i]) > 0
            ? FixedColumnWidth(fixed(columns[i]))
            : FlexColumnWidth(flex(columns[i])),
    };

    final headerTable = Container(
      color: AppColors.navyMid,
      child: Table(
        columnWidths: widths,
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: const TableBorder(
          verticalInside: BorderSide(color: Color(0x33FFFFFF), width: 1),
          bottom: BorderSide(color: AppColors.navyDark, width: 1.5),
        ),
        children: [
          TableRow(
            children: [
              for (final c in columns)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                  alignment: c['center'] == true
                      ? Alignment.center
                      : Alignment.centerLeft,
                  child: Text(
                    c['label']?.toString() ?? '',
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.15,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    final bodyTable = Table(
      columnWidths: widths,
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: const TableBorder(
        horizontalInside: BorderSide(color: Color(0xFFE2E8F0), width: 1),
        verticalInside: BorderSide(color: Color(0xFFE2E8F0), width: 1),
        bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1),
      ),
      children: [
        for (var i = 0; i < rows.length; i++)
          TableRow(
            decoration: BoxDecoration(
                color: i.isEven ? Colors.white : const Color(0xFFF6F8FF)),
            children: [
              for (final c in columns) _valueCell(context, c, rows[i]),
            ],
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(
            width: math.max(constraints.maxWidth, minWidth),
            height: constraints.maxHeight,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  headerTable,
                  Expanded(child: SingleChildScrollView(child: bodyTable)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
