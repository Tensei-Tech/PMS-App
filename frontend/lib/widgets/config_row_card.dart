// lib/widgets/config_row_card.dart
// Row-style list card (Sr., labelled columns, status chip, action buttons), like the
// Preventive list. Everything it shows comes from the module's list-card config in
// the database: the Sr. label, the columns (label, case keys, separator, icon), the
// action buttons and the placeholder for an empty value.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../modules/core/models/base_record.dart';
import '../theme/app_theme.dart';
import '../utils/translation_helper.dart';

class ConfigRowCard extends StatelessWidget {
  final ModuleRecord record;
  final int? index;

  /// module_settings <module_key> / list_card
  final Map<String, dynamic> config;

  /// What each action key of the config does (edit, view, pdf, delete ...).
  final Map<String, VoidCallback> onAction;

  const ConfigRowCard({
    super.key,
    required this.record,
    required this.config,
    required this.onAction,
    this.index,
  });

  // The same neutral colors as the Preventive list card
  static const Color _kSlate = Color(0xFF64748B);
  static const Color _kLine = Color(0xFFCBD5E1);
  static const Color _kSoft = Color(0xFFF8FAFC);
  static const Color _kDivider = Color(0xFFE2E8F0);

  // Icon names the database config may use
  static const Map<String, IconData> _icons = {
    'person': Icons.person_outline_rounded,
    'tag': Icons.tag_rounded,
    'calendar': Icons.calendar_today_outlined,
    'shield': Icons.shield_outlined,
    'place': Icons.place_outlined,
    'edit': Icons.edit_outlined,
    'view': Icons.visibility_outlined,
    'pdf': Icons.picture_as_pdf_outlined,
    'delete': Icons.delete_outline_rounded,
  };

  List<Map<String, dynamic>> _list(String key) {
    final raw = config[key];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
  }

  /// A case key's answer: the top level of extra_fields, then the form's copies.
  String _answer(String key) {
    final extra = record.extraFields;
    for (final container in [
      extra,
      extra['extra_field_values'],
      extra['dynamic_extra_fields'],
      extra['commonForm'],
    ]) {
      if (container is Map) {
        final v = container[key]?.toString().trim() ?? '';
        if (v.isNotEmpty && v != 'null') return v;
      }
    }
    return '';
  }

  String _value(Map<String, dynamic> column) {
    final keys = (column['keys'] is List)
        ? (column['keys'] as List).map((e) => e.toString()).toList()
        : const <String>[];
    final parts = keys.map(_answer).where((v) => v.isNotEmpty).toList();
    final shown = parts.join(column['join']?.toString() ?? ' ');
    return shown.isEmpty ? (config['empty_value']?.toString() ?? '') : shown;
  }

  Widget _divider(double margin) => Container(
        width: 1,
        height: 26,
        margin: EdgeInsets.symmetric(horizontal: margin),
        color: _kDivider,
      );

  /// A boxed badge cell (label above, value below), for a column with "style": "badge".
  Widget _badge(BuildContext context, Map<String, dynamic> column, bool wide) {
    final width = (column['width'] as num?)?.toDouble() ?? (wide ? 105 : 82);
    return Container(
      height: 38,
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _kSoft,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: _kLine),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            TranslationHelper.translate(context, column['label']?.toString()),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: _kSlate,
              height: 1,
            ),
          ),
          const SizedBox(height: 2),
          Tooltip(
            message: _value(column),
            child: Text(
              _value(column),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.navyDark,
                height: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _column(BuildContext context, Map<String, dynamic> column) {
    final icon = _icons[column['icon']?.toString()];
    return SizedBox(
      height: 38,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 11.5, color: _kSlate),
                const SizedBox(width: 3.5),
              ],
              Flexible(
                child: Text(
                  TranslationHelper.translate(
                      context, column['label']?.toString()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: _kSlate,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Tooltip(
            message: _value(column),
            child: Text(
              _value(column),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.navyDark,
                height: 1.15,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(BuildContext context, Map<String, dynamic> action) {
    final onTap = onAction[action['key']?.toString() ?? ''];
    if (onTap == null) return const SizedBox.shrink();
    final label =
        TranslationHelper.translate(context, action['label']?.toString());
    final isDelete = action['key'] == 'delete';
    final color = isDelete ? AppColors.dangerRed : AppColors.navyDark;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            height: 38,
            width: 42,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: _kLine, width: 1.1),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(_icons[action['icon']?.toString()],
                    size: 14, color: color),
                const SizedBox(height: 1.5),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 8,
                    fontWeight: FontWeight.w600,
                    color: color,
                    height: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final columns = _list('columns');
    final actions = _list('actions');
    const statusColor = AppColors.navyMid;

    // The row as wide as the list gives it: columns share the width on a wide
    // screen, and keep their own width (the row scrolls) on a narrow one
    Widget rowContent(bool wide) {
      final margin = wide ? 8.0 : 4.0;
      final status = Container(
        height: 34,
        width: wide ? 140 : 120,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: statusColor.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                TranslationHelper.translate(context, record.status),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: statusColor,
                  height: 1,
                ),
              ),
            ),
          ],
        ),
      );

      final cells = <Widget>[];
      for (int i = 0; i < columns.length; i++) {
        final column = columns[i];
        if (column['style'] == 'badge') {
          cells.add(_badge(context, column, wide));
          cells.add(SizedBox(width: wide ? 6 : 4));
          continue;
        }
        final body = _column(context, column);
        final flex = (column['flex'] as num?)?.toInt() ?? 3;
        final width = (column['width'] as num?)?.toDouble() ?? 110;
        cells.add(wide
            ? Expanded(flex: flex, child: body)
            : SizedBox(width: width, child: body));
        // a divider between the plain columns
        final nextIsPlain =
            i + 1 < columns.length && columns[i + 1]['style'] != 'badge';
        if (nextIsPlain) cells.add(_divider(margin));
      }

      return Row(
        children: [
          if (index != null) ...[
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _kSoft,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _kLine),
              ),
              child: Text(
                '${TranslationHelper.translate(context, config['sr_label']?.toString())} $index',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: AppColors.navyDark,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          ...cells,
          _divider(margin),
          status,
          _divider(margin),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final a in actions) _action(context, a)],
          ),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kLine, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 1250) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: rowContent(true),
            );
          }
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: rowContent(false),
            ),
          );
        },
      ),
    );
  }
}
