// lib/screens/itsso_cases_list_screen.dart
// ITSSO (POCSO) cases of one Time Wise period or one IO, in the same table as
// the Case Wise tab.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/excel_export_helper.dart';
import '../widgets/itsso_cases_table.dart';

class ItssoCasesListScreen extends StatefulWidget {
  final String title;

  /// A Time Wise period label, e.g. '1 to 3 months'.
  final String? period;

  /// An IO Wise io_uid ('Unassigned' for cases with no IO).
  final String? io;

  const ItssoCasesListScreen({
    super.key,
    required this.title,
    this.period,
    this.io,
  });

  @override
  State<ItssoCasesListScreen> createState() => _ItssoCasesListScreenState();
}

class _ItssoCasesListScreenState extends State<ItssoCasesListScreen> {
  List<dynamic> _cases = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final query = <String, String>{
        'page_size': '10000',
        if (widget.period != null) 'period': widget.period!,
        if (widget.io != null) 'io': widget.io!,
      };
      final uri = Uri.parse('${ApiConfig.baseUrl}/itsso/cases/')
          .replace(queryParameters: query);
      final res = await ApiService().get(uri.toString());
      if (res.isSuccess && res.data != null) {
        final data = res.data;
        _cases = data is Map
            ? List<dynamic>.from(data['results'] ?? const [])
            : List<dynamic>.from(data as List);
      } else {
        _error = 'Failed to load cases.';
      }
    } catch (e) {
      debugPrint('[ItssoCasesListScreen] load error: $e');
      _error = 'Failed to load cases.';
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _exportExcel() {
    if (_cases.isEmpty) return;
    final rows = _cases.asMap().entries.map((entry) {
      final c = ItssoCasesTable.asMap(entry.value);
      final green = ItssoCasesTable.isChargesheeted(c);
      return [
        c['sr_no']?.toString() ?? '${entry.key + 1}',
        c['case_number']?.toString() ?? '—',
        ItssoCasesTable.sectionAct(c),
        ItssoCasesTable.chargeSheetInfo(c),
        c['assigned_officer']?.toString() ?? 'Unassigned',
        c['itsso_status']?.toString() ?? (green ? 'Chargesheeted' : 'Pending'),
        green ? '—' : 'Remind to IO',
      ];
    }).toList();
    final name = widget.title
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    ExcelExportHelper.exportTableToCsv(
      headers: ItssoCasesTable.columns,
      rows: rows,
      filename: '${name}_Cases.csv',
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = !_isLoading && _error == null;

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

    final countBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.navyMid.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '${_cases.length} ${_cases.length == 1 ? 'Case' : 'Cases'}',
        style: GoogleFonts.poppins(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.navyMid,
        ),
      ),
    );

    final excelButton = ElevatedButton.icon(
      onPressed: _cases.isEmpty ? null : _exportExcel,
      icon: const Icon(Icons.download_rounded, size: 16, color: Colors.white),
      label: Text(
        'Excel',
        style: GoogleFonts.poppins(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF107C41),
        disabledBackgroundColor: Colors.grey.shade400,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

    Widget body;
    if (_isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!,
                style: GoogleFonts.poppins(color: AppColors.lightSubText)),
            const SizedBox(height: 8),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    } else if (_cases.isEmpty) {
      body = Center(
        child: Text(
          'No cases found',
          style: GoogleFonts.poppins(
            fontSize: 14,
            color: AppColors.lightSubText,
          ),
        ),
      );
    } else {
      body = ItssoCasesTable(cases: _cases, onRefresh: _load);
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FF),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isMobile = constraints.maxWidth < 650;
            return Padding(
              padding: EdgeInsets.fromLTRB(
                isMobile ? 12 : 24,
                isMobile ? 12 : 16,
                isMobile ? 12 : 24,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      backButton,
                      const SizedBox(width: 14),
                      Flexible(
                        child: Text(
                          widget.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: isMobile ? 16 : 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navyDark,
                          ),
                        ),
                      ),
                      if (ready) ...[const SizedBox(width: 10), countBadge],
                      const Spacer(),
                      excelButton,
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(child: body),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
