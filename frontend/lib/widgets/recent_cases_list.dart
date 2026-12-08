import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// One row of [RecentCasesList].
class RecentCaseRow {
  const RecentCaseRow({
    required this.crimeNo,
    required this.type,
    required this.station,
    required this.date,
    required this.status,
    required this.statusColor,
    this.onTap,
  });

  final String crimeNo;
  final String type;
  final String station;
  final String date;
  final String status;
  final Color statusColor;
  final VoidCallback? onTap;
}

/// Dashboard "Recent Cases": one row per case under column headings. On a
/// narrow screen each case is a small block and there are no headings. Long
/// text wraps, so nothing is cut or overlaps.
class RecentCasesList extends StatelessWidget {
  const RecentCasesList({super.key, required this.rows});

  final List<RecentCaseRow> rows;

  static const double _tableWidth = 720;
  static const double _statusWidth = 148;
  static const Color _borderColor = Color(0xFFE2E8F0);
  static const Color _dividerColor = Color(0xFFF1F5F9);
  static const Color _headerBg = Color(0xFFF8FAFC);
  static const Color _headerText = Color(0xFF64748B);
  static const Color _mutedText = Color(0xFF475569);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final table = box.maxWidth >= _tableWidth;
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Material(
            color: Colors.white,
            child: Column(
              children: [
                if (table)
                  Container(
                    constraints: const BoxConstraints(minHeight: 42),
                    decoration: const BoxDecoration(
                      color: _headerBg,
                      border: Border(
                        bottom: BorderSide(color: _borderColor, width: 1.2),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    child: _columns(
                      [
                        for (final h in const [
                          'Crime No.',
                          'Type',
                          'Police Station',
                          'Date',
                          'Status',
                        ])
                          Semantics(
                            header: true,
                            child: _text(
                              h,
                              size: 11.5,
                              weight: FontWeight.w700,
                              color: _headerText,
                              letterSpacing: 0.1,
                            ),
                          ),
                      ],
                      trailing: const SizedBox(width: 20),
                    ),
                  ),
                for (final (i, row) in rows.indexed) ...[
                  if (i > 0)
                    const Divider(
                        height: 1, thickness: 1, color: _dividerColor),
                  Semantics(
                    button: row.onTap != null,
                    label:
                        '${row.crimeNo}, ${row.type}, ${row.station}, ${row.date}, ${row.status}',
                    child: InkWell(
                      onTap: row.onTap,
                      hoverColor: _headerBg,
                      splashColor: AppColors.navyMid.withValues(alpha: 0.06),
                      highlightColor: _dividerColor,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 11),
                          child: table ? _tableRow(row) : _blockRow(row),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _columns(List<Widget> cells, {Widget? trailing}) {
    Widget left(Widget cell) =>
        Align(alignment: Alignment.centerLeft, child: cell);
    return Row(
      children: [
        Expanded(flex: 15, child: left(cells[0])),
        const SizedBox(width: 12),
        Expanded(flex: 11, child: left(cells[1])),
        const SizedBox(width: 12),
        Expanded(flex: 14, child: left(cells[2])),
        const SizedBox(width: 12),
        SizedBox(width: 96, child: left(cells[3])),
        const SizedBox(width: 12),
        SizedBox(width: _statusWidth, child: left(cells[4])),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing,
        ],
      ],
    );
  }

  Widget _tableRow(RecentCaseRow row) => _columns(
        [
          _crimeNo(row),
          _text(row.type, weight: FontWeight.w500),
          _text(row.station, color: _mutedText),
          _text(row.date, color: _mutedText, tabularFigures: true),
          _status(row),
        ],
        trailing: row.onTap != null
            ? const Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: Color(0xFF94A3B8),
              )
            : const SizedBox(width: 16),
      );

  Widget _blockRow(RecentCaseRow row) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _crimeNo(row)),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _statusWidth),
              child: _status(row),
            ),
          ],
        ),
        const SizedBox(height: 4),
        _text(row.type, weight: FontWeight.w500),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: _text(row.station, size: 12, color: _mutedText),
            ),
            const SizedBox(width: 10),
            _text(row.date, size: 12, color: _mutedText, tabularFigures: true),
          ],
        ),
      ],
    );
  }

  Widget _crimeNo(RecentCaseRow row) => _text(
        row.crimeNo,
        weight: FontWeight.w600,
        color: AppColors.navyDark,
        tabularFigures: true,
      );

  Widget _status(RecentCaseRow row) {
    final textColor = Color.lerp(row.statusColor, AppColors.navyDark, 0.45)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: row.statusColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: row.statusColor.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration:
                BoxDecoration(color: row.statusColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: _text(
              row.status,
              size: 11.5,
              weight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _text(
    String text, {
    double size = 13,
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.navyDark,
    double? letterSpacing,
    bool tabularFigures = false,
  }) {
    return Text(
      text,
      style: GoogleFonts.poppins(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: letterSpacing,
        fontFeatures:
            tabularFigures ? const [FontFeature.tabularFigures()] : null,
      ),
    );
  }
}
