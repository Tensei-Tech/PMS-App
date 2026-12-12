import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/muddemal_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/monthly_crime_comparative_table.dart'
    show showReportCasesDialog;

/// The police "Stolen and Recovered Property" statement in one table: crime
/// heads down the side, then four periods across (the month, the same month
/// last year, and both years up to the month). Case counts open the cases
/// behind them.
class StolenRecoveredStatement extends StatelessWidget {
  final Map report;

  const StolenRecoveredStatement({super.key, required this.report});

  /// Below this the table scrolls sideways; above it, it fits the screen
  static const _minWidth = 1100.0;
  static const _srWidth = 40.0;
  static const _particularWidth = 130.0;
  static const _valueFlex = [10, 10, 9, 18, 18, 9];
  static const _headings = ['Reg.', 'Det.', '%', 'Stolen', 'Recovered', '%'];
  static const _border = BorderSide(color: Color(0xFFCBD5E1));

  /// This year's periods cream, last year's blue
  static const _periodColors = [Color(0xFFFDF6E7), Color(0xFFEEF2FF)];

  @override
  Widget build(BuildContext context) {
    final periods = (report['periods'] as List).cast<String>();
    final rows = (report['rows'] as List).cast<Map>();

    return LayoutBuilder(builder: (context, constraints) {
      final width =
          constraints.maxWidth < _minWidth ? _minWidth : constraints.maxWidth;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'STOLEN AND RECOVERED PROPERTY - ${report['unit']}',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark,
                  ),
                ),
              ),
              _table(context, periods, rows),
            ],
          ),
        ),
      );
    });
  }

  Widget _table(BuildContext context, List<String> periods, List<Map> rows) {
    // Screen text, or what the server's screen_text setting puts for it
    final t = context.read<MuddemalProvider>().screenText;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: _border, left: _border),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 60,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _cell(t('Sr.\nNo'), width: _srWidth, bold: true),
                _cell(t('Particular'), width: _particularWidth, bold: true),
                for (var i = 0; i < periods.length; i++)
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(
                          child: _cell(periods[i],
                              bold: true,
                              fontSize: 13,
                              background: _periodColors[i % 2]),
                        ),
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var c = 0; c < _headings.length; c++)
                                Expanded(
                                  flex: _valueFlex[c],
                                  child: _cell(t(_headings[c]),
                                      bold: true,
                                      color: AppColors.dangerRed,
                                      background: _periodColors[i % 2]),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          for (final row in rows) _row(context, periods, row),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, List<String> periods, Map row) {
    final particular = row['particular'].toString();
    final srNo = row['sr_no'].toString();
    final kind = row['kind'];
    final bold = kind == 'subtotal' || kind == 'total';
    final color = switch (kind) {
      'subtotal' => AppColors.infoBlue,
      'total' => AppColors.dangerRed,
      _ => AppColors.navyDark,
    };

    return SizedBox(
      height: 34,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (srNo.isEmpty)
            _cell(particular,
                width: _srWidth + _particularWidth, bold: true, color: color)
          else ...[
            _cell(srNo, width: _srWidth, bold: true),
            _cell(particular,
                width: _particularWidth,
                bold: true,
                color: color,
                alignment: Alignment.centerLeft),
          ],
          for (var i = 0; i < periods.length; i++)
            Expanded(
              child: _values(context, row['values'][i] as Map,
                  '$particular • ${periods[i]}', bold, color,
                  background: _periodColors[i % 2]),
            ),
        ],
      ),
    );
  }

  Widget _values(
      BuildContext context, Map v, String period, bool bold, Color color,
      {required Color background}) {
    final nf = NumberFormat('#,##,##0');
    final t = context.read<MuddemalProvider>().screenText;
    VoidCallback? openCases(String title, String key) {
      final ids = (v[key] as List).cast<String>();
      if (ids.isEmpty) return null;
      return () => showReportCasesDialog(context,
          title: title, subtitle: period, caseIds: ids);
    }

    final cells = [
      ('${v['registered']}', openCases(t('Registered'), 'registered_case_ids')),
      ('${v['detected']}', openCases(t('Detected'), 'detected_case_ids')),
      ('${v['detected_percent']}', null),
      (nf.format(v['stolen']), null),
      (nf.format(v['recovered']), null),
      ('${v['recovered_percent']}', null),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var c = 0; c < cells.length; c++)
          Expanded(
            flex: _valueFlex[c],
            child: _cell(cells[c].$1,
                bold: bold,
                color: color,
                background: background,
                onTap: cells[c].$2,
                tooltip: t('Click to view cases')),
          ),
      ],
    );
  }

  Widget _cell(
    String text, {
    double? width,
    bool bold = false,
    double fontSize = 11.5,
    Color color = AppColors.navyDark,
    Color? background,
    Alignment alignment = Alignment.center,
    VoidCallback? onTap,
    String tooltip = '',
  }) {
    final cell = Container(
      width: width,
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: background,
        border: const Border(right: _border, bottom: _border),
      ),
      // Narrow columns shrink a long amount instead of cutting it off
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: fontSize,
            fontWeight:
                bold || onTap != null ? FontWeight.w700 : FontWeight.w500,
            color: color,
            height: 1.2,
            decoration: onTap == null ? null : TextDecoration.underline,
          ),
        ),
      ),
    );
    if (onTap == null) return cell;
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(onTap: onTap, child: cell),
      ),
    );
  }
}
