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
  static const double _statusWidth = 156;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final table = box.maxWidth >= _tableWidth;
      return Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.lightBorder),
        ),
        child: Column(
          children: [
            if (table)
              Container(
                decoration: const BoxDecoration(
                  color: AppColors.navyMid,
                  border: Border(
                      bottom:
                          BorderSide(color: AppColors.goldPrimary, width: 3)),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: _columns([
                  for (final h in const [
                    'Crime No.',
                    'Type',
                    'Police Station',
                    'Date',
                    'Status',
                  ])
                    _text(h,
                        size: 12, weight: FontWeight.w600, color: Colors.white),
                ]),
              ),
            for (final (i, row) in rows.indexed) ...[
              if (i > 0)
                const Divider(
                    height: 1, thickness: 1, color: AppColors.lightBorder),
              InkWell(
                onTap: row.onTap,
                hoverColor: AppColors.lightBg,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: table ? _tableRow(row) : _blockRow(row),
                ),
              ),
            ],
          ],
        ),
      );
    });
  }

  Widget _columns(List<Widget> cells) {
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
        SizedBox(width: 92, child: left(cells[3])),
        const SizedBox(width: 12),
        SizedBox(width: _statusWidth, child: left(cells[4])),
      ],
    );
  }

  Widget _tableRow(RecentCaseRow row) => _columns([
        _crimeNo(row),
        _text(row.type),
        _text(row.station, color: AppColors.lightSubText),
        _text(row.date, color: AppColors.lightSubText),
        _status(row),
      ]);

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
        const SizedBox(height: 3),
        _text(row.type),
        const SizedBox(height: 3),
        Row(
          children: [
            Expanded(
              child:
                  _text(row.station, size: 12, color: AppColors.lightSubText),
            ),
            const SizedBox(width: 10),
            _text(row.date, size: 12, color: AppColors.lightSubText),
          ],
        ),
      ],
    );
  }

  Widget _crimeNo(RecentCaseRow row) =>
      _text(row.crimeNo, weight: FontWeight.w600, color: AppColors.navyMid);

  Widget _status(RecentCaseRow row) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: row.statusColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration:
                BoxDecoration(color: row.statusColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(child: _text(row.status, size: 12, weight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _text(
    String text, {
    double size = 13,
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.navyDark,
  }) {
    return Text(
      text,
      style:
          GoogleFonts.poppins(fontSize: size, fontWeight: weight, color: color),
    );
  }
}
