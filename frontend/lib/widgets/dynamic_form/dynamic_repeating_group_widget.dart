// lib/widgets/dynamic_form/dynamic_repeating_group_widget.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../services/dynamic_options_service.dart';
import '../../theme/app_theme.dart';
import 'dynamic_control_factory.dart';
import 'dynamic_field_model.dart';
import 'victim_abc_name_field.dart';

/// Renders repeating group rows dynamically driven by child fields where
/// [DynamicFieldDef.parentFieldKey] == [fieldDef.fieldKey].
/// Evaluates child field conditions strictly within the row's own context.
class DynamicRepeatingGroupWidget extends StatefulWidget {
  final DynamicFieldDef fieldDef;
  final List<DynamicFieldDef> childFields;
  final dynamic value;
  final ValueChanged<List<Map<String, dynamic>>>? onChanged;
  final bool readOnly;
  final int? maxItems;
  final String? groupByFieldKey;
  final String? groupOptionsSource;

  /// Live form values, passed to child controls (for `rows:` option sources).
  final Map<String, dynamic>? formValues;

  /// layout 'by_type' list drawn as its Recovered Property register only
  /// (its own tab, field_config layout 'recovery_of'): one line per stolen
  /// item, no Add / Remove
  final bool recoveryOnly;

  /// field_config layout 'part_of' (A.D. Post Mortem, FSL / CA tabs): this
  /// list's person cards with only one tab's fields ([childFields]), no Add /
  /// Remove / Known-Unknown switch (those are on the list's own tab); the
  /// value of [titleFieldKey] (e.g. the name) follows the card title
  final bool partOnly;
  final String? titleFieldKey;

  /// Fields per line for a 'part_of' view, from the view's own field_config
  /// card_columns, in place of the list's (A.D. Post Mortem: all five fields
  /// on one line). Null keeps the list's.
  final int? cardColumns;

  const DynamicRepeatingGroupWidget({
    super.key,
    required this.fieldDef,
    required this.childFields,
    this.value,
    this.onChanged,
    this.readOnly = false,
    this.maxItems,
    this.groupByFieldKey,
    this.groupOptionsSource,
    this.formValues,
    this.recoveryOnly = false,
    this.partOnly = false,
    this.titleFieldKey,
    this.cardColumns,
  });

  @override
  State<DynamicRepeatingGroupWidget> createState() =>
      _DynamicRepeatingGroupWidgetState();
}

class _DynamicRepeatingGroupWidgetState
    extends State<DynamicRepeatingGroupWidget> {
  List<Map<String, dynamic>> _rows = [];
  List<String> _groupOptions = [];
  bool _isLoadingGroups = false;
  final Map<String, bool> _expandedGroups = {};
  final Map<String, TextEditingController> _rowControllers = {};

  // field_config layout 'by_type' (e.g. Theft stolen property): the list is
  // shown grouped by each row's type, one line per row
  List<String> _typeOptions = [];
  // Options of the line's dropdowns that come from an options source
  final Map<String, List<String>> _cellOptions = {};

  // Item cards (by_type lists that track recovery): folded type groups, and
  // the one item of a several-item group that is open for editing
  final Set<String> _foldedTypes = {};
  int? _openItem;
  final GlobalKey _openItemKey = GlobalKey();

  // field_config fold_on_add (POCSO / CAW victims): the one person card that
  // is open; the others show a one-line summary. Null: none open (one card
  // alone is always open).
  int? _openCard;

  // With the filled Add button (Cheating: Victims) the user may delete the
  // last card; it then stays deleted instead of a blank one coming back
  bool _clearedByUser = false;
  bool get _keepsCleared =>
      _clearedByUser && widget.fieldDef.fieldConfig?['add_style'] == 'filled';

  @override
  void initState() {
    super.initState();
    _initRows();
    _initGroupOptions();
    _initTypeOptions();
    _initCellOptions();
  }

  @override
  void didUpdateWidget(covariant DynamicRepeatingGroupWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _initRows();
    }
  }

  @override
  void dispose() {
    for (final c in _rowControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _initRows() {
    if (widget.value is List) {
      _rows = (widget.value as List)
          .map((item) => item is Map
              ? Map<String, dynamic>.from(item)
              : <String, dynamic>{})
          .toList();
    } else {
      _rows = [];
    }
    if (_rows.isEmpty &&
        !_keepsCleared &&
        (widget.fieldDef.fieldKey.contains('accused') ||
            widget.fieldDef.fieldKey.contains('injured') ||
            widget.fieldDef.fieldKey.contains('deceased') ||
            widget.fieldDef.fieldKey.contains('damage') ||
            widget.fieldDef.fieldConfig?['start_with_one_row'] == true ||
            _isSingleRow)) {
      _rows.add({});
    }
    for (final r in _rows) {
      _fillSwitchDefault(r);
    }
    if (widget.groupByFieldKey != null) {
      for (final r in _rows) {
        final g = r[widget.groupByFieldKey]?.toString();
        if (g != null && g.trim().isNotEmpty) {
          _expandedGroups[g.trim().toLowerCase()] = true;
        }
      }
    }
  }

  Future<void> _initGroupOptions() async {
    final optSrc = widget.groupOptionsSource;
    if (optSrc != null && optSrc.isNotEmpty) {
      setState(() => _isLoadingGroups = true);
      try {
        final opts = await DynamicOptionsService().fetchOptions(optSrc);
        if (mounted) {
          setState(() {
            _groupOptions = opts;
            _isLoadingGroups = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _isLoadingGroups = false);
      }
    }
  }

  /// The form values with this row's answers on top, so a row control that
  /// follows another column (e.g. Section after the row's Act) reads the row.
  Map<String, dynamic> _rowScoped(Map<String, dynamic> row) => {
        ...?widget.formValues,
        ...row,
        // The list's other rows (the victim name picker keeps names unique)
        siblingRowsKey: [
          for (final r in _rows)
            if (!identical(r, row)) r,
        ],
      };

  /// A group limited to one row always shows that row, with no Add / Remove
  bool get _isSingleRow => widget.maxItems == 1;

  void _addRow([Map<String, dynamic>? initialValues]) {
    if (widget.maxItems != null && _rows.length >= widget.maxItems!) {
      return;
    }
    final newRow = <String, dynamic>{};
    if (initialValues != null) {
      newRow.addAll(initialValues);
    }
    _fillNextVictimName(newRow);
    _fillSwitchDefault(newRow);
    setState(() {
      _rows.add(newRow);
      _openItem = _rows.length - 1;
      // A new victim opens; the ones before it fold
      _openCard = _rows.length - 1;
      final t = _typeFieldKey;
      if (t != null) _foldedTypes.remove(newRow[t]?.toString().trim() ?? '');
    });
    widget.onChanged?.call(List.from(_rows));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _openItemKey.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(ctx,
            duration: const Duration(milliseconds: 250), alignment: 0.2);
      }
    });
  }

  /// A new victim card starts with the next free "ABC <n>" name (its title
  /// field is a victim name picker); the officer can change it.
  void _fillNextVictimName(Map<String, dynamic> row) {
    final k = _titleKey;
    if (k == null || (row[k]?.toString().trim() ?? '').isNotEmpty) return;
    final f = widget.childFields.where((c) => c.fieldKey == k).firstOrNull;
    if (f == null || !isVictimAbcSource(f.optionsSource)) return;
    final used = {for (final r in _rows) abcVictimName(r[k]?.toString())};
    var n = 1;
    while (used.contains('ABC $n')) {
      n++;
    }
    row[k] = 'ABC $n';
  }

  void _removeRow(int index) {
    if (index >= 0 && index < _rows.length) {
      setState(() {
        _rows.removeAt(index);
        _clearedByUser = _rows.isEmpty;
        _openItem = null;
        final open = _openCard;
        if (open != null) {
          _openCard = open == index ? null : (open > index ? open - 1 : open);
        }
        for (final c in _rowControllers.values) {
          c.dispose();
        }
        _rowControllers.clear();
      });
      widget.onChanged?.call(List.from(_rows));
    }
  }

  void _updateRowField(int index, String fieldKey, dynamic val) {
    if (index >= 0 && index < _rows.length) {
      final old = _rows[index][fieldKey];
      _rows[index][fieldKey] = val;
      if (old != null && old.toString() != (val?.toString() ?? '')) {
        _clearDependents(index, fieldKey);
      }
      if (fieldKey == _typeFieldKey &&
          (old?.toString() ?? '') != (val?.toString() ?? '')) {
        _clearHiddenAfterTypeChange(index);
      }
      if (_recoveryPanelFields.any((c) => c.fieldKey == fieldKey)) {
        _syncRecovered(index);
      }
      _fillProducts(index, fieldKey);
      widget.onChanged?.call(List.from(_rows));
      // Returned: one answer at a time, so the panel redraws as it is typed
      final ret = _returnFields.any((c) => c.fieldKey == fieldKey);
      if (ret &&
          (old?.toString().trim().isEmpty ?? true) !=
              (val?.toString().trim().isEmpty ?? true) &&
          mounted) {
        setState(() {});
      }
    }
  }

  /// The row's type changed: answers of fields the new type does not show
  /// are emptied, so they are not saved with the wrong type
  void _clearHiddenAfterTypeChange(int index) {
    final row = _rows[index];
    for (final child in widget.childFields) {
      if (child.fieldKey == _typeFieldKey) continue;
      if (_isChildVisibleInRow(child, row)) continue;
      if (!row.containsKey(child.fieldKey)) continue;
      row.remove(child.fieldKey);
      _rowControllers.remove('${index}_${child.fieldKey}')?.dispose();
    }
  }

  /// Empties the row's columns that follow [fieldKey] (field_config
  /// depends_on, e.g. Section after Act), and theirs in turn.
  void _clearDependents(int index, String fieldKey, [int depth = 0]) {
    if (depth > 5) return;
    for (final child in widget.childFields) {
      if (child.fieldConfig?['depends_on']?.toString() != fieldKey) continue;
      if (_rows[index][child.fieldKey] == null) continue;
      _rows[index][child.fieldKey] = null;
      _rowControllers['${index}_${child.fieldKey}']?.clear();
      _clearDependents(index, child.fieldKey, depth + 1);
    }
  }

  TextEditingController _getController(
      int index, String fieldKey, dynamic val) {
    final k = '${index}_$fieldKey';
    final strVal = val?.toString() ?? '';
    final ctrl = _rowControllers.putIfAbsent(
      k,
      () => TextEditingController(text: strVal),
    );
    if (ctrl.text != strVal &&
        val != null &&
        !(FocusManager.instance.primaryFocus?.hasFocus ?? false)) {
      ctrl.value = ctrl.value.copyWith(
        text: strVal,
        selection: TextSelection.collapsed(offset: strVal.length),
      );
    }
    return ctrl;
  }

  /// Shown while its row parent (itself shown) has the given value, e.g. a
  /// relative's name needs "Body Funeral by Relative", which needs Unknown
  bool _isChildVisibleInRow(DynamicFieldDef child, Map<String, dynamic> row,
      [Set<String>? seen]) {
    // layout 'by_type': field_config show_for_types lists the row types that
    // show the field (a list too long for depends_on_value)
    final showFor =
        _typeFieldKey == null ? null : child.fieldConfig?['show_for_types'];
    if (showFor is List) {
      var t = _rowType(row);
      if (t.isEmpty) {
        t = widget.fieldDef.fieldConfig?['untyped_as']?.toString().trim() ?? '';
      }
      final lower = t.toLowerCase();
      return showFor.any((s) => s.toString().trim().toLowerCase() == lower);
    }
    if (child.dependsOnFieldKey == null ||
        child.dependsOnFieldKey!.trim().isEmpty) {
      return true;
    }

    final parentKey = child.dependsOnFieldKey!.trim();
    var rawVal = row[parentKey];
    // layout 'by_type': a row saved before it had a type shows the fields
    // of field_config untyped_as (e.g. Name / Description / Value)
    if (parentKey == _typeFieldKey &&
        (rawVal == null || rawVal.toString().trim().isEmpty)) {
      rawVal = widget.fieldDef.fieldConfig?['untyped_as'];
    }
    if (rawVal == null) return false;

    final visiting = seen ?? <String>{};
    if (!visiting.add(child.fieldKey)) return false;
    final parent =
        widget.childFields.where((f) => f.fieldKey == parentKey).firstOrNull;
    if (parent != null && !_isChildVisibleInRow(parent, row, visiting)) {
      return false;
    }

    return dependsOnValueMatches(rawVal, child.dependsOnValue);
  }

  @override
  Widget build(BuildContext context) {
    if (_typeFieldKey != null) {
      return widget.recoveryOnly
          ? _buildRecoveryOnlyLayout()
          : _buildByTypeLayout();
    }
    // If grouped by a category/type (e.g. MPDA Crime Chart in 12 sections)
    if (widget.groupByFieldKey != null &&
        widget.groupByFieldKey!.isNotEmpty &&
        _groupOptions.isNotEmpty) {
      return _buildGroupedSections();
    }

    if (_cardColumns != null) return _buildPersonCards();
    return _buildStandardRepeatingGroup();
  }

  Widget _buildStandardRepeatingGroup() {
    final canAdd = !widget.readOnly &&
        (widget.maxItems == null || _rows.length < widget.maxItems!);
    final addText = widget.fieldDef.fieldKey.contains('accused')
        ? 'Add Accused'
        : widget.fieldDef.fieldKey.contains('victim')
            ? 'Add Victim'
            : widget.fieldDef.fieldKey.contains('injured')
                ? 'Add Injured Person'
                : widget.fieldDef.fieldKey.contains('deceased')
                    ? 'Add Deceased Person'
                    : widget.fieldDef.fieldKey.contains('damage')
                        ? 'Add Damaged Property'
                        : 'Add';
    // field_config add_style "filled" (Cheating: Victims): a navy "+ Add"
    // button on the right of the group's name
    final filledAdd = widget.fieldDef.fieldConfig?['add_style'] == 'filled';
    // field_config hide_label (Cheating: Victims): no heading over the cards
    final hideLabel = widget.fieldDef.fieldConfig?['hide_label'] == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The Add button sits right next to the group's name
        Row(
          children: [
            Flexible(
              fit: filledAdd ? FlexFit.tight : FlexFit.loose,
              child: hideLabel
                  ? const SizedBox.shrink()
                  : Text(
                      widget.fieldDef.fieldLabel,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navyDark,
                      ),
                    ),
            ),
            if (canAdd) const SizedBox(width: 12),
            if (canAdd && filledAdd)
              FilledButton.icon(
                onPressed: () => _addRow(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.navyMid,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: Text(
                  addText,
                  style: GoogleFonts.poppins(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
              )
            else if (canAdd)
              TextButton.icon(
                onPressed: () => _addRow(),
                icon: const Icon(Icons.add_circle_outline,
                    size: 16, color: AppColors.navyMid),
                label: Text(
                  addText,
                  style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navyMid),
                ),
              ),
          ],
        ),
        if (_rows.isEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.lightBorder,
                style: BorderStyle.solid,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.inbox_outlined,
                  size: 16,
                  color: AppColors.lightSubText.withValues(alpha: 0.7),
                ),
                const SizedBox(width: 8),
                Text(
                  'No ${widget.fieldDef.fieldLabel} added yet',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: AppColors.lightSubText,
                  ),
                ),
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              return _buildRowCard(index, _rows[index]);
            },
          ),
      ],
    );
  }

  Widget _buildRowCard(
    int index,
    Map<String, dynamic> row, {
    String? groupLabel,
    int? itemNumber,
  }) {
    final isAccused = widget.fieldDef.fieldKey.contains('accused');
    final isGang = widget.fieldDef.fieldKey.contains('gang');
    final isVictim = widget.fieldDef.fieldKey.contains('victim');
    final isInjured = widget.fieldDef.fieldKey.contains('injured');
    final isDeceased = widget.fieldDef.fieldKey.contains('deceased');
    final isDamage = widget.fieldDef.fieldKey.contains('damage');
    // Other groups are numbered by their own name: "Complainant 1", "Complainant 2"
    final titleText = groupLabel != null
        ? '$groupLabel Crime #${itemNumber ?? (index + 1)}'
        : isAccused
            ? 'Accused Person #${index + 1}'
            : isGang
                ? 'Member #${index + 1}'
                : isVictim
                    ? 'Victim #${index + 1}'
                    : isInjured
                        ? 'Injured Person #${index + 1}'
                        : isDeceased
                            ? 'Deceased Person #${index + 1}'
                            : isDamage
                                ? 'Damaged Property #${index + 1}'
                                : '${widget.fieldDef.fieldLabel} ${index + 1}';

    final visibleChildren = widget.childFields
        .where((child) => _isChildVisibleInRow(child, row))
        .where((child) =>
            widget.groupByFieldKey == null ||
            child.fieldKey != widget.groupByFieldKey)
        .toList();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                titleText,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyMid,
                ),
              ),
              if (!widget.readOnly && !_isSingleRow)
                IconButton(
                  icon: const Icon(Icons.delete_outline,
                      size: 18, color: AppColors.dangerRed),
                  tooltip: 'Remove',
                  onPressed: () => _removeRow(index),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 550;

              String? headingOf(DynamicFieldDef child) {
                final h = child.fieldConfig?['heading']?.toString().trim();
                return (h == null || h.isEmpty) ? null : h;
              }

              Widget control(DynamicFieldDef child) {
                final val = row[child.fieldKey];
                final ctrl = _getController(index, child.fieldKey, val);
                // A checkbox's own date-time (e.g. Inquest Panchanama) is
                // kept in the row as '<key>_date'
                final dateKey = '${child.fieldKey}_date';
                final h = headingOf(child);
                final isDuplicateHeading = h != null &&
                    child.fieldLabel.trim().toLowerCase() ==
                        h.trim().toLowerCase();
                return DynamicControlFactory(
                  fieldDef: child,
                  controller: ctrl,
                  value: val,
                  readOnly: widget.readOnly,
                  hideLabel: isDuplicateHeading,
                  formValues: _rowScoped(row),
                  dateController: child.fieldType == 'checkbox'
                      ? _getController(index, dateKey, row[dateKey])
                      : null,
                  // The date-time button may fill "now" while it is drawn, so
                  // the form hears of it after this frame
                  onDateChanged: child.fieldType == 'checkbox'
                      ? (dt) => WidgetsBinding.instance.addPostFrameCallback(
                          (_) => _updateRowField(index, dateKey, dt))
                      : null,
                  onChanged: (newVal) {
                    _updateRowField(index, child.fieldKey, newVal);
                    // Show / hide the fields that depend on this answer
                    if (mounted) setState(() {});
                  },
                );
              }

              // field_config 'heading' puts a heading above that field, so
              // a long row reads in parts (e.g. Post Mortem, FSL / CA)

              Widget heading(String text, bool first) => Padding(
                    padding: EdgeInsets.only(top: first ? 0 : 6, bottom: 2),
                    child: Text(
                      text,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navyMid,
                      ),
                    ),
                  );

              if (isWide && visibleChildren.length >= 2) {
                final n = visibleChildren.length;
                // field_config one_line (Cheating: Victims): every box on one
                // line, with the 12px gaps between them counted
                final oneLine =
                    widget.fieldDef.fieldConfig?['one_line'] == true;
                final colWidth = oneLine
                    ? (constraints.maxWidth - 12 * (n - 1)) / n
                    : (constraints.maxWidth - 24) / n;
                final items = <Widget>[];
                for (final child in visibleChildren) {
                  final h = headingOf(child);
                  if (h != null) {
                    items.add(SizedBox(
                      width: constraints.maxWidth,
                      child: heading(h, items.isEmpty),
                    ));
                  }
                  final isFullWidth = child.fieldType == 'textarea' ||
                      child.fieldType == 'repeating_group' ||
                      child.fieldType == 'charges';
                  final itemWidth = isFullWidth
                      ? constraints.maxWidth
                      : (colWidth > 150
                          ? colWidth
                          : (constraints.maxWidth - 12) / 2);
                  items.add(SizedBox(width: itemWidth, child: control(child)));
                }
                return Wrap(spacing: 12, runSpacing: 10, children: items);
              }

              final items = <Widget>[];
              for (final child in visibleChildren) {
                final h = headingOf(child);
                if (h != null) items.add(heading(h, items.isEmpty));
                items.add(Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: control(child),
                ));
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: items,
              );
            },
          ),
        ],
      ),
    );
  }

  void _toggleCategory(String opt, String groupKey, bool checked) {
    final isOther = opt.trim().toLowerCase().contains('other');
    final knownKeys = _groupOptions
        .where((g) => !g.trim().toLowerCase().contains('other'))
        .map((g) => g.trim().toLowerCase())
        .toSet();

    setState(() {
      if (checked) {
        // Multiple categories can be selected simultaneously
        _expandedGroups[groupKey] = true;

        final hasRow = _rows.any((r) {
          final rowVal =
              (r[widget.groupByFieldKey]?.toString().trim().toLowerCase() ??
                  '');
          if (isOther) {
            return rowVal == groupKey ||
                (rowVal.isNotEmpty && !knownKeys.contains(rowVal));
          }
          return rowVal == groupKey;
        });

        if (!hasRow) {
          _rows.add({
            widget.groupByFieldKey!: opt,
          });
        }
      } else {
        _expandedGroups[groupKey] = false;

        _rows.removeWhere((r) {
          final rowVal =
              (r[widget.groupByFieldKey]?.toString().trim().toLowerCase() ??
                  '');
          if (isOther) {
            return rowVal == groupKey ||
                (rowVal.isNotEmpty && !knownKeys.contains(rowVal));
          }
          return rowVal == groupKey;
        });

        // Clean up text controllers
        for (final c in _rowControllers.values) {
          c.dispose();
        }
        _rowControllers.clear();
      }
    });
    widget.onChanged?.call(List<Map<String, dynamic>>.from(_rows));
  }

  Widget _buildGroupRowForm(
    String opt,
    String groupKey,
    List<MapEntry<int, Map<String, dynamic>>> groupRows,
  ) {
    final isOther = opt.trim().toLowerCase().contains('other');

    if (groupRows.isEmpty) {
      final newRow = <String, dynamic>{widget.groupByFieldKey!: opt};
      _rows.add(newRow);
      groupRows = [MapEntry(_rows.length - 1, newRow)];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < groupRows.length; i++) ...[
          if (i > 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Divider(height: 1, color: AppColors.lightBorder),
            ),
          _buildSingleCrimeRow(
            opt: opt,
            groupKey: groupKey,
            index: groupRows[i].key,
            row: groupRows[i].value,
            itemNumber: groupRows.length > 1 ? i + 1 : null,
            canDelete: groupRows.length > 1 && !widget.readOnly,
            isOther: isOther,
          ),
        ],
        if (!widget.readOnly) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                setState(() {
                  _rows.add({widget.groupByFieldKey!: opt});
                });
                widget.onChanged?.call(List<Map<String, dynamic>>.from(_rows));
              },
              icon: const Icon(Icons.add_circle_outline,
                  size: 16, color: AppColors.navyMid),
              label: Text(
                'Add Another CR',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyMid,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSingleCrimeRow({
    required String opt,
    required String groupKey,
    required int index,
    required Map<String, dynamic> row,
    required int? itemNumber,
    required bool canDelete,
    required bool isOther,
  }) {
    final visibleChildren = widget.childFields
        .where((child) => _isChildVisibleInRow(child, row))
        .where((child) =>
            widget.groupByFieldKey == null ||
            child.fieldKey != widget.groupByFieldKey)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (itemNumber != null) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Crime #$itemNumber',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyMid,
                ),
              ),
              if (canDelete)
                IconButton(
                  icon: const Icon(Icons.delete_outline,
                      size: 18, color: AppColors.dangerRed),
                  tooltip: 'Remove',
                  onPressed: () => _removeRow(index),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        if (isOther) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Specify Crime Type / Name',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navyDark,
                      ),
                    ),
                    const Text(
                      ' *',
                      style: TextStyle(
                        color: AppColors.dangerRed,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _getController(
                    index,
                    'mpda_crime_other_type',
                    row['mpda_crime_other_type'] ??
                        row['other_crime_type'] ??
                        (row['mpda_crime_type'] != opt
                            ? row['mpda_crime_type']
                            : ''),
                  ),
                  readOnly: widget.readOnly,
                  style: GoogleFonts.poppins(
                      fontSize: 13, color: AppColors.lightText),
                  decoration: InputDecoration(
                    hintText:
                        'Type other crime name (e.g. Cyber Crime, Financial Fraud...)',
                    hintStyle: GoogleFonts.poppins(
                        fontSize: 12, color: AppColors.lightSubText),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    filled: true,
                    fillColor: widget.readOnly
                        ? const Color(0xFFF8FAFC)
                        : Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide:
                          const BorderSide(color: AppColors.lightBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide:
                          const BorderSide(color: AppColors.lightBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide: const BorderSide(
                          color: AppColors.navyMid, width: 1.5),
                    ),
                  ),
                  onChanged: (text) {
                    _updateRowField(index, 'mpda_crime_other_type', text);
                    _updateRowField(index, 'other_crime_type', text);
                    _updateRowField(index, 'mpda_crime_type',
                        text.trim().isNotEmpty ? text.trim() : opt);
                  },
                ),
              ],
            ),
          ),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 550;
            if (isWide && visibleChildren.length >= 2) {
              return Wrap(
                spacing: 12,
                runSpacing: 10,
                children: visibleChildren.map((child) {
                  final val = row[child.fieldKey];
                  final ctrl = _getController(index, child.fieldKey, val);
                  final colWidth =
                      (constraints.maxWidth - 24) / visibleChildren.length;
                  final isFullWidth = child.fieldType == 'textarea' ||
                      child.fieldType == 'repeating_group' ||
                      child.fieldType == 'charges';
                  final itemWidth = isFullWidth
                      ? constraints.maxWidth
                      : (colWidth > 150
                          ? colWidth
                          : (constraints.maxWidth - 12) / 2);
                  return SizedBox(
                    width: itemWidth,
                    child: DynamicControlFactory(
                      fieldDef: child,
                      controller: ctrl,
                      value: val,
                      readOnly: widget.readOnly,
                      formValues: _rowScoped(row),
                      onChanged: (newVal) {
                        _updateRowField(index, child.fieldKey, newVal);
                      },
                    ),
                  );
                }).toList(),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: visibleChildren.map((child) {
                final val = row[child.fieldKey];
                final ctrl = _getController(index, child.fieldKey, val);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DynamicControlFactory(
                    fieldDef: child,
                    controller: ctrl,
                    value: val,
                    readOnly: widget.readOnly,
                    formValues: _rowScoped(row),
                    onChanged: (newVal) {
                      _updateRowField(index, child.fieldKey, newVal);
                    },
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildGroupedSections() {
    if (_isLoadingGroups) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.fieldDef.fieldLabel,
          style: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.navyDark,
          ),
        ),
        const SizedBox(height: 8),
        ..._groupOptions.map((opt) {
          final groupKey = opt.trim().toLowerCase();
          final isOther = groupKey.contains('other');

          final knownKeys = _groupOptions
              .where((g) => !g.trim().toLowerCase().contains('other'))
              .map((g) => g.trim().toLowerCase())
              .toSet();

          final groupRows = _rows.asMap().entries.where((e) {
            final rowVal = (e.value[widget.groupByFieldKey]
                    ?.toString()
                    .trim()
                    .toLowerCase() ??
                '');
            if (isOther) {
              return rowVal == groupKey ||
                  (rowVal.isNotEmpty && !knownKeys.contains(rowVal));
            }
            return rowVal == groupKey;
          }).toList();

          final isChecked =
              groupRows.isNotEmpty || (_expandedGroups[groupKey] == true);

          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(
                color: isChecked ? AppColors.navyMid : AppColors.lightBorder,
                width: isChecked ? 1.5 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: isChecked
                      ? AppColors.navyMid.withValues(alpha: 0.04)
                      : Colors.white,
                  child: InkWell(
                    onTap: widget.readOnly
                        ? null
                        : () => _toggleCategory(opt, groupKey, !isChecked),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Checkbox(
                            value: isChecked,
                            activeColor: AppColors.navyMid,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            onChanged: widget.readOnly
                                ? null
                                : (bool? val) => _toggleCategory(
                                    opt, groupKey, val ?? false),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              opt,
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: isChecked
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isChecked
                                    ? AppColors.navyDark
                                    : AppColors.lightText,
                              ),
                            ),
                          ),
                          Icon(
                            isChecked
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            color: isChecked
                                ? AppColors.navyMid
                                : AppColors.lightSubText,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (isChecked) ...[
                  const Divider(height: 1, color: AppColors.lightBorder),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: _buildGroupRowForm(opt, groupKey, groupRows),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }

  // ── field_config card_columns: compact cards, N fields per line ─────────

  /// field_config {"card_columns": 4}: each row is a compact card with that
  /// many fields per line (two on a phone), the Add button in the heading
  int? get _cardColumns {
    if (widget.cardColumns != null && widget.cardColumns! > 0) {
      return widget.cardColumns;
    }
    final c = widget.fieldDef.fieldConfig?['card_columns'];
    return (c is num && c > 0) ? c.toInt() : null;
  }

  /// "Injured Person" for "Injured Persons"
  String get _singular {
    final l = widget.fieldDef.fieldLabel.trim();
    return l.endsWith('s') && !l.endsWith('ss')
        ? l.substring(0, l.length - 1)
        : l;
  }

  Widget _cardsAddButton() => SizedBox(
        height: 28,
        child: ElevatedButton.icon(
          key: const ValueKey('cards_add'),
          onPressed: () => _addRow(),
          icon: const Icon(Icons.add, size: 14),
          label: Text('Add',
              style: GoogleFonts.poppins(
                  fontSize: 12, fontWeight: FontWeight.w500)),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.navyMid,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            minimumSize: const Size(0, 28),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
        ),
      );

  /// field_config {"header_switch": {"field": "<child key>", "options":
  /// ["Known", "Unknown"]}}: that child is a small switch in the card's
  /// heading (not a field in the card); a new card takes the first option
  String? get _switchKey {
    final s = widget.fieldDef.fieldConfig?['header_switch'];
    final k = s is Map ? s['field']?.toString().trim() ?? '' : '';
    return k.isEmpty ? null : k;
  }

  List<String> get _switchOptions {
    final s = widget.fieldDef.fieldConfig?['header_switch'];
    final o = s is Map ? s['options'] : null;
    return o is List ? [for (final x in o) x.toString()] : const [];
  }

  void _fillSwitchDefault(Map<String, dynamic> row) {
    final k = _switchKey;
    if (k == null || _switchOptions.isEmpty) return;
    if ((row[k]?.toString().trim() ?? '').isEmpty) {
      row[k] = _switchOptions.first;
    }
  }

  Widget _headerSwitch(int index, Map<String, dynamic> row) {
    final k = _switchKey!;
    final current = row[k]?.toString().trim() ?? '';
    return Container(
      key: ValueKey('card_switch_$index'),
      height: 26,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.lightBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in _switchOptions)
            InkWell(
              key: ValueKey('card_switch_${index}_$o'),
              onTap: widget.readOnly || o == current
                  ? null
                  : () {
                      _updateRowField(index, k, o);
                      _clearHiddenAfterTypeChange(index);
                      widget.onChanged?.call(List.from(_rows));
                      setState(() {});
                    },
              child: Container(
                width: 78,
                alignment: Alignment.center,
                color: o == current ? AppColors.navyMid : Colors.transparent,
                child: Text(o,
                    style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight:
                            o == current ? FontWeight.w600 : FontWeight.w500,
                        color: o == current
                            ? Colors.white
                            : AppColors.lightSubText)),
              ),
            ),
        ],
      ),
    );
  }

  bool get _cardsCanAdd =>
      !widget.partOnly &&
      !widget.readOnly &&
      (widget.maxItems == null || _rows.length < widget.maxItems!);

  /// field_config fold_on_add: one card open at a time, a new card opens and
  /// the others fold; Add sits under the cards, on the right
  bool get _foldOnAdd =>
      widget.fieldDef.fieldConfig?['fold_on_add'] == true && !widget.partOnly;

  bool _isCardOpen(int index) =>
      !_foldOnAdd || _rows.length == 1 || _openCard == index;

  /// The child whose value names the card (field_config title_field)
  String? get _titleKey {
    if (widget.titleFieldKey != null) return widget.titleFieldKey;
    final k = widget.fieldDef.fieldConfig?['title_field']?.toString().trim();
    return (k == null || k.isEmpty) ? null : k;
  }

  /// A folded card's summary: its first few short answers ("24 · Female")
  String _cardSummary(Map<String, dynamic> row, List<DynamicFieldDef> shown) {
    final parts = <String>[];
    for (final c in shown) {
      if (c.fieldKey == _titleKey || c.fieldType == 'checkbox') continue;
      final v = row[c.fieldKey]?.toString().trim() ?? '';
      if (v.isEmpty || v.length > 24) continue;
      parts.add(v);
      if (parts.length == 3) break;
    }
    return parts.isEmpty ? 'Not filled yet' : parts.join(' · ');
  }

  /// Blue "+ Add victim" under the cards, on the right (fold_on_add)
  Widget _foldAddButton() {
    final label =
        widget.fieldDef.fieldConfig?['add_label']?.toString().trim() ?? '';
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: FilledButton.icon(
          key: const ValueKey('cards_add_bottom'),
          onPressed: () => _addRow(),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.navyAccent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          icon: const Icon(Icons.add, size: 18),
          label: Text(label.isEmpty ? 'Add ${_singular.toLowerCase()}' : label,
              style: GoogleFonts.poppins(
                  fontSize: 13, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  Widget _buildPersonCards() {
    // No heading of its own (the tab names the list); Add is in the last
    // card's heading
    if (_rows.isEmpty) {
      return Row(
        children: [
          Expanded(
            child: Text(
              widget.partOnly
                  ? 'Add a ${_singular.toLowerCase()} first'
                  : 'No ${widget.fieldDef.fieldLabel.toLowerCase()} added yet',
              style: GoogleFonts.poppins(
                  fontSize: 12, color: AppColors.lightSubText),
            ),
          ),
          if (_cardsCanAdd) _cardsAddButton(),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _rows.length; i++) _personCard(i),
        if (_foldOnAdd && _cardsCanAdd) _foldAddButton(),
      ],
    );
  }

  /// field_config pairs_with: the tick's own date & time field, drawn
  /// under it in one cell (the tick is that field's label)
  DynamicFieldDef? _pairedField(DynamicFieldDef c) {
    final k = c.fieldConfig?['pairs_with']?.toString().trim() ?? '';
    if (k.isEmpty || c.fieldType != 'checkbox') return null;
    return widget.childFields.where((f) => f.fieldKey == k).firstOrNull;
  }

  /// How many fields a tick opens: those that wait for it, and the ones
  /// that wait for those (a tick's own date & time is not counted, it sits
  /// in the tick's tile)
  int _unlockCount(DynamicFieldDef tick) {
    final paired = {
      for (final c in widget.childFields) _pairedField(c)?.fieldKey,
    };
    final opened = <String>{};
    var wave = {tick.fieldKey};
    while (wave.isNotEmpty) {
      final next = <String>{};
      for (final c in widget.childFields) {
        final dep = c.dependsOnFieldKey?.trim() ?? '';
        if (wave.contains(dep) && opened.add(c.fieldKey)) next.add(c.fieldKey);
      }
      wave = next;
    }
    return opened.where((k) => !paired.contains(k)).length;
  }

  Widget _personCard(int index) {
    final row = _rows[index];
    final paired = {
      for (final c in widget.childFields) _pairedField(c)?.fieldKey,
    }..remove(null);
    final switchKey = widget.partOnly ? null : _switchKey;
    final tickKey = _tickKey;
    // header_tick (Same as complainant): on one card only, so it is offered
    // on every card until one has it, then only on that one
    final tickOwner = _tickOwner;
    final showTick = tickKey != null &&
        !widget.partOnly &&
        (tickOwner == null || tickOwner == index);
    final hasHeaderExtra = switchKey != null || showTick;
    final visible = widget.childFields
        .where((c) => !paired.contains(c.fieldKey))
        .where((c) => c.fieldKey != switchKey)
        .where((c) => c.fieldKey != tickKey)
        .where((c) => _isChildVisibleInRow(c, row))
        .toList();
    final canRemove = !widget.readOnly && !_isSingleRow && !widget.partOnly;
    // partOnly: "Deceased Person · Ramesh Patil", so each card is known
    final titleKey = _titleKey;
    final named =
        titleKey == null ? '' : row[titleKey]?.toString().trim() ?? '';
    final open = _isCardOpen(index);
    // Fold mode: the card is named by its victim ("ABC 2")
    final title = named.isEmpty
        ? _singular
        : (_foldOnAdd ? named : '$_singular · $named');
    final summary = _foldOnAdd && !open ? _cardSummary(row, visible) : '';

    final header = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(width: 3, color: AppColors.navyMid),
          Expanded(
            child: Container(
              color: _tint,
              padding: const EdgeInsets.fromLTRB(11, 6, 6, 6),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                        color: _chip, shape: BoxShape.circle),
                    child: Text('${index + 1}',
                        style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navyMid)),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    fit: hasHeaderExtra ? FlexFit.loose : FlexFit.tight,
                    child: Text(title,
                        key: ValueKey('card_title_$index'),
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navyMid)),
                  ),
                  if (switchKey != null) ...[
                    const SizedBox(width: 12),
                    _headerSwitch(index, row),
                  ],
                  if (showTick) ...[
                    const SizedBox(width: 12),
                    _headerTick(index, row),
                  ],
                  if (summary.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(summary,
                          key: ValueKey('card_summary_$index'),
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                              fontSize: 12, color: AppColors.lightSubText)),
                    ),
                  ] else if (hasHeaderExtra || _foldOnAdd)
                    const Spacer(),
                  if (index == _rows.length - 1 &&
                      _cardsCanAdd &&
                      !_foldOnAdd) ...[
                    _cardsAddButton(),
                    const SizedBox(width: 4),
                  ],
                  if (canRemove && (!_foldOnAdd || _rows.length > 1))
                    Tooltip(
                      message: 'Remove',
                      child: InkWell(
                        key: ValueKey('cards_remove_$index'),
                        borderRadius: BorderRadius.circular(6),
                        hoverColor: const Color(0xFFFFEBEE),
                        onTap: () => _removeRow(index),
                        child: const SizedBox(
                          width: 30,
                          height: 30,
                          child: Icon(Icons.delete_outline,
                              size: 18, color: AppColors.dangerRed),
                        ),
                      ),
                    ),
                  if (_foldOnAdd && _rows.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(left: 2, right: 4),
                      child: Icon(
                          open
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: AppColors.navyMid),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    // Fold mode: tapping the heading opens this card and folds the others
    // (tapping the open one folds it)
    final headerTap = _foldOnAdd && _rows.length > 1
        ? InkWell(
            key: ValueKey('card_toggle_$index'),
            onTap: () => setState(() => _openCard = open ? null : index),
            child: header,
          )
        : header;

    return Container(
      key: ValueKey('card_$index'),
      margin: EdgeInsets.only(top: index == 0 ? 0 : 8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          headerTap,
          if (open)
            const Divider(
                height: 1, thickness: 1, color: AppColors.lightBorder),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: LayoutBuilder(builder: (context, constraints) {
                const gap = 12.0;
                final w = constraints.maxWidth;
                final cols = w >= 640 ? _cardColumns! : 2;
                final colW = (w - gap * (cols - 1)) / cols;
                final widths = <double>[];
                final cells = <Widget?>[];
                final ticks = <DynamicFieldDef?>[];
                for (final c in visible) {
                  // field_config heading: a heading line above the field, so
                  // a long card reads in parts (Post Mortem, FSL / CA); none
                  // when the field's own label already says it
                  // (none in a tab of its own: the tab names it)
                  final h = widget.partOnly
                      ? ''
                      : c.fieldConfig?['heading']?.toString().trim() ?? '';
                  if (h.isNotEmpty &&
                      h.toLowerCase() != c.fieldLabel.trim().toLowerCase()) {
                    widths.add(w);
                    cells.add(Padding(
                      key: ValueKey('card_heading_${index}_${c.fieldKey}'),
                      padding: EdgeInsets.only(top: cells.isEmpty ? 0 : 4),
                      child: Text(h,
                          style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navyMid)),
                    ));
                    ticks.add(null);
                  }
                  double width;
                  Widget? child;
                  final pair = _pairedField(c);
                  final span = c.fieldConfig?['card_span'];
                  if (pair != null) {
                    // Tick and its date & time: one column
                    width = colW;
                    child = _tickWithDate(index, row, c, pair);
                  } else if (span is num && span >= 1) {
                    // field_config card_span: the columns it takes (1 keeps an
                    // address to one column, beside the fields of its line)
                    final n = span.toInt().clamp(1, cols);
                    width = colW * n + gap * (n - 1);
                    child = _cardControl(index, row, c);
                  } else if (c.fieldType == 'checkbox') {
                    // One column on a wide card, so four ticks share a line (a
                    // long label shrinks to fit); the whole line on a phone
                    width = cols < 4 ? w : colW;
                    child = null; // drawn below, once its line is known
                  } else {
                    // An address takes two columns on a wide card (one line,
                    // growing as it is typed); a list the whole line
                    width = c.fieldType == 'repeating_group'
                        ? w
                        : c.fieldType == 'textarea'
                            ? (cols >= 4 ? colW * 2 + gap : w)
                            : colW;
                    child = _cardControl(index, row, c);
                  }
                  widths.add(width);
                  cells.add(child);
                  ticks.add(child == null ? c : null);
                }
                // The line each cell falls on (as the Wrap lays them out), and
                // whether that line has a labelled box
                final lineOf = <int>[];
                var line = 0;
                var used = 0.0;
                for (final width in widths) {
                  final next = used == 0 ? width : used + gap + width;
                  if (used > 0 && next > w + 0.5) {
                    line++;
                    used = width;
                  } else {
                    used = next;
                  }
                  lineOf.add(line);
                }
                final withBox = {
                  for (var i = 0; i < cells.length; i++)
                    if (ticks[i] == null) lineOf[i],
                };
                final items = <Widget>[
                  for (var i = 0; i < cells.length; i++)
                    SizedBox(
                      width: widths[i],
                      child: cells[i] ??
                          Padding(
                            // Level with the boxes beside it (below their
                            // labels); a line of ticks only has none
                            padding: EdgeInsets.only(
                                top: withBox.contains(lineOf[i]) ? 19 : 0),
                            // The tick fills its column, so the ticks line up
                            child: SizedBox(
                              width: double.infinity,
                              child: _checkTile(index, ticks[i]!),
                            ),
                          ),
                    ),
                ];
                return Wrap(spacing: gap, runSpacing: 8, children: items);
              }),
            ),
        ],
      ),
    );
  }

  /// The tick and its date & time in one tile, exactly as high as a field
  /// beside it (label and box), so tops and bottoms line up. The tile has a
  /// header strip (the tick, its name and, before it is ticked, a "+N more"
  /// badge for the fields it opens) over a value line: the date & time once
  /// ticked (tap to pick), else a lock and "Tick to unlock" (tap to tick).
  Widget _tickWithDate(int index, Map<String, dynamic> row,
      DynamicFieldDef tick, DynamicFieldDef date) {
    final on = _isTicked(row[tick.fieldKey]);
    final more = on ? 0 : _unlockCount(tick);
    final dt = row[date.fieldKey]?.toString().trim() ?? '';
    void toggle() {
      _updateRowField(index, tick.fieldKey, !on);
      setState(() {});
    }

    // An empty field of the same kind, unseen, gives the height
    final twin = DynamicControlFactory(
      fieldDef: date.copyWith(
          fieldType: 'text',
          fieldKey: '${date.fieldKey}__size',
          fieldLabel: 'Size'),
      dense: true,
      readOnly: true,
    );

    final header = Semantics(
      checked: on,
      label: _shortLabel(tick.fieldLabel),
      child: InkWell(
        key: ValueKey('card_check_${index}_${tick.fieldKey}'),
        onTap: widget.readOnly ? null : toggle,
        child: Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: on ? const Color(0xFFECEEF8) : const Color(0xFFF7F8FB),
            border: Border(
                bottom: BorderSide(
                    color: on
                        ? const Color(0xFFC5CAE9)
                        : const Color(0xFFE3E7EE))),
          ),
          child: Row(
            children: [
              Container(
                width: 15,
                height: 15,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? AppColors.navyMid : Colors.white,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                      color: on ? AppColors.navyMid : AppColors.lightText,
                      width: 1.5),
                ),
                child: on
                    ? const Icon(Icons.check, size: 11, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 7),
              // A long name (PM Report Received) shrinks to fit its column
              // rather than being cut
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _shortLabel(tick.fieldLabel),
                    maxLines: 1,
                    style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: on ? AppColors.navyMid : AppColors.navyDark),
                  ),
                ),
              ),
              if (more > 0)
                Container(
                  key: ValueKey('card_more_${index}_${tick.fieldKey}'),
                  margin: const EdgeInsets.only(left: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3E7F5),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '+$more more',
                    style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navyMid),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final value = on
        ? InkWell(
            key: ValueKey('card_cell_${index}_${date.fieldKey}'),
            onTap: widget.readOnly
                ? null
                : () => _pickTickDateTime(index, date.fieldKey, dt),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      dt.isEmpty ? 'DD/MM/YYYY HH:mm' : dt,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight:
                              dt.isEmpty ? FontWeight.w400 : FontWeight.w500,
                          color: dt.isEmpty ? _muted : AppColors.lightText),
                    ),
                  ),
                  if (!widget.readOnly)
                    const Icon(Icons.edit_calendar_rounded,
                        size: 16, color: AppColors.navyMid),
                ],
              ),
            ),
          )
        : InkWell(
            key: ValueKey('card_wait_${index}_${date.fieldKey}'),
            onTap: widget.readOnly ? null : toggle,
            child: Container(
              key: ValueKey('card_cell_${index}_${date.fieldKey}'),
              color: const Color(0xFFFAFAFD),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline_rounded,
                      size: 14, color: AppColors.navyLight),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Tick to unlock',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.navyLight),
                    ),
                  ),
                ],
              ),
            ),
          );

    return Stack(
      key: ValueKey('card_tile_${index}_${tick.fieldKey}'),
      children: [
        IgnorePointer(
          child: Opacity(opacity: 0, child: ExcludeSemantics(child: twin)),
        ),
        Positioned.fill(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            // Drawn over the contents, so the thicker ticked border does not
            // move them: ticked and unticked tiles stay level
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: on ? AppColors.navyMid : AppColors.lightBorder,
                width: on ? 1.5 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Expanded(child: value),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Date picker, then time picker; saved as dd/MM/yyyy HH:mm
  Future<void> _pickTickDateTime(int index, String key, String current) async {
    final now = DateTime.now();
    var initial = now;
    final m =
        RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})(?:\s+(\d{1,2}):(\d{2}))?')
            .firstMatch(current);
    if (m != null) {
      initial = DateTime(
        int.parse(m.group(3)!),
        int.parse(m.group(2)!),
        int.parse(m.group(1)!),
        int.tryParse(m.group(4) ?? '') ?? 0,
        int.tryParse(m.group(5) ?? '') ?? 0,
      );
    }
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
    );
    if (!mounted) return;
    final text = DateFormat('dd/MM/yyyy HH:mm').format(DateTime(d.year, d.month,
        d.day, t?.hour ?? initial.hour, t?.minute ?? initial.minute));
    _rowControllers['${index}_$key']?.text = text;
    _updateRowField(index, key, text);
    setState(() {});
  }

  // ── field_config header_tick: a tick in one card's heading ─────────────

  /// field_config {"header_tick": {"field": "<child checkbox key>", "copy":
  /// {"<child key>": "<form field key>", ...}}} (Attempt to Murder Same as
  /// complainant): the tick sits in the card heading, on one card only;
  /// ticking copies the form fields into that card's boxes, which are then
  /// read-only until it is unticked
  Map<String, dynamic>? get _tickConfig {
    final t = widget.fieldDef.fieldConfig?['header_tick'];
    return t is Map ? Map<String, dynamic>.from(t) : null;
  }

  String? get _tickKey {
    final k = _tickConfig?['field']?.toString().trim() ?? '';
    return k.isEmpty ? null : k;
  }

  Map<String, String> get _tickCopy {
    final c = _tickConfig?['copy'];
    return c is Map
        ? {for (final e in c.entries) e.key.toString(): e.value.toString()}
        : const {};
  }

  /// The card that has the tick, if any
  int? get _tickOwner {
    final k = _tickKey;
    if (k == null) return null;
    for (var i = 0; i < _rows.length; i++) {
      if (_isTicked(_rows[i][k])) return i;
    }
    return null;
  }

  Widget _headerTick(int index, Map<String, dynamic> row) {
    final k = _tickKey!;
    final on = _isTicked(row[k]);
    final label = widget.childFields
            .where((c) => c.fieldKey == k)
            .firstOrNull
            ?.fieldLabel ??
        'Same as complainant';
    void toggle() {
      _updateRowField(index, k, !on);
      if (!on) {
        final values = widget.formValues ?? const <String, dynamic>{};
        for (final e in _tickCopy.entries) {
          final v = values[e.value]?.toString() ?? '';
          _updateRowField(index, e.key, v);
          _rowControllers['${index}_${e.key}']?.text = v;
        }
      }
      setState(() {});
    }

    return Semantics(
      checked: on,
      label: label,
      child: InkWell(
        key: ValueKey('card_tick_$index'),
        borderRadius: BorderRadius.circular(6),
        onTap: widget.readOnly ? null : toggle,
        child: Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
                color: on ? AppColors.navyMid : AppColors.lightBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                  on
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  size: 16,
                  color: on ? AppColors.navyMid : AppColors.lightSubText),
              const SizedBox(width: 6),
              Text(label,
                  style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.lightText)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cardControl(int index, Map<String, dynamic> row, DynamicFieldDef c,
      {bool hideLabel = false}) {
    final val = row[c.fieldKey];
    // Copied by the heading tick: read-only while it is ticked
    final k = _tickKey;
    final copied =
        k != null && _isTicked(row[k]) && _tickCopy.containsKey(c.fieldKey);
    return DynamicControlFactory(
      key: ValueKey('card_cell_${index}_${c.fieldKey}'),
      dense: true,
      hideLabel: hideLabel,
      oneLineTextArea: c.fieldType == 'textarea',
      fieldDef: c,
      controller: _getController(index, c.fieldKey, val),
      value: val,
      readOnly: widget.readOnly || copied,
      formValues: _rowScoped(row),
      onChanged: (v) {
        _updateRowField(index, c.fieldKey, v);
        // Show / hide the fields that depend on this answer
        if (mounted) setState(() {});
      },
    );
  }

  /// A checkbox as a tile the height of the boxes beside it; its label is
  /// always shown in full
  Widget _checkTile(int index, DynamicFieldDef c) {
    final on = _isTicked(_rows[index][c.fieldKey]);
    return Semantics(
      checked: on,
      label: _shortLabel(c.fieldLabel),
      child: InkWell(
        key: ValueKey('card_check_${index}_${c.fieldKey}'),
        borderRadius: BorderRadius.circular(8),
        onTap: widget.readOnly
            ? null
            : () {
                _updateRowField(index, c.fieldKey, !on);
                setState(() {});
              },
        child: Container(
          height: 38,
          padding: const EdgeInsets.only(left: 10, right: 14),
          decoration: BoxDecoration(
            color: on ? _tint : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
                color: on ? AppColors.navyMid : AppColors.lightBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? AppColors.navyMid : Colors.white,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                      color: on ? AppColors.navyMid : _muted, width: 1.5),
                ),
                child: on
                    ? const Icon(Icons.check, size: 14, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 8),
              // A long label shrinks a little to keep the tick to one column
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _shortLabel(c.fieldLabel),
                    maxLines: 1,
                    softWrap: false,
                    style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: on ? AppColors.navyMid : AppColors.lightText),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── layout 'by_type': grouped by type, one line per row ─────────────────

  /// field_config {"layout": "by_type", "type_field": "<child key>"}
  String? get _typeFieldKey {
    final c = widget.fieldDef.fieldConfig;
    if (c == null || c['layout']?.toString() != 'by_type') return null;
    final k = c['type_field']?.toString().trim() ?? '';
    return k.isEmpty ? null : k;
  }

  DynamicFieldDef? get _typeField {
    final k = _typeFieldKey;
    if (k == null) return null;
    return widget.childFields.where((f) => f.fieldKey == k).firstOrNull;
  }

  Future<void> _initTypeOptions() async {
    final tf = _typeField;
    if (tf == null) return;
    final fromConfig = <String>[...tf.options];
    final raw = fromConfig.isEmpty ? (tf.fieldConfig?['options']) : null;
    if (raw is List) {
      for (final o in raw) {
        final s = (o is Map ? (o['value'] ?? o['label']) : o)?.toString() ?? '';
        if (s.trim().isNotEmpty) fromConfig.add(s.trim());
      }
    }
    if (fromConfig.isNotEmpty) {
      setState(() => _typeOptions = fromConfig);
    }
    final src = tf.optionsSource;
    if (src == null || src.trim().isEmpty) return;
    try {
      final opts = await DynamicOptionsService().fetchOptions(src);
      if (mounted && opts.isNotEmpty) setState(() => _typeOptions = opts);
    } catch (_) {}
  }

  String _rowType(Map<String, dynamic> row) =>
      row[_typeFieldKey]?.toString().trim() ?? '';

  /// Column label without the "1. " numbering of the stacked form
  static String _shortLabel(String label) =>
      label.replaceFirst(RegExp(r'^\s*\d+\.\s*'), '').trim();

  /// First number in a value ("₹50,000 / USD 500" -> 50000)
  static double _amount(dynamic v) {
    final m = RegExp(r'\d[\d,]*(\.\d+)?').firstMatch(v?.toString() ?? '');
    if (m == null) return 0;
    return double.tryParse(m.group(0)!.replaceAll(',', '')) ?? 0;
  }

  static final NumberFormat _inr = NumberFormat.decimalPattern('en_IN');

  String _rupees(double v) => '₹${_inr.format(v.round())}';

  /// Sum of the row's value fields (field_config sum_value) that it shows
  double _rowValue(Map<String, dynamic> row) {
    var total = 0.0;
    for (final c in widget.childFields) {
      if (c.fieldConfig?['sum_value'] != true) continue;
      if (!_isChildVisibleInRow(c, row)) continue;
      total += _amount(row[c.fieldKey]);
    }
    return total;
  }

  /// Columns of a type's group: the fields shown for that type (or for any
  /// of the group's rows, e.g. "Other Metal" opened in one row only)
  List<DynamicFieldDef> _groupColumns(
      String type, List<Map<String, dynamic>> rows) {
    final typeKey = _typeFieldKey!;
    final probe = <String, dynamic>{if (type.isNotEmpty) typeKey: type};
    return widget.childFields.where((c) {
      if (_isRecovery(c)) return false; // drawn under Recovered Property
      if (c.fieldKey == typeKey) return type.isEmpty;
      if (_isChildVisibleInRow(c, probe)) return true;
      return rows.any((r) => _isChildVisibleInRow(c, r));
    }).toList();
  }

  /// Options of the line's dropdowns that only name an options source
  Future<void> _initCellOptions() async {
    if (_typeFieldKey == null) return;
    for (final c in widget.childFields) {
      if (c.fieldKey == _typeFieldKey || c.fieldType != 'dropdown') continue;
      if (_staticOptions(c).isNotEmpty) continue;
      final src = c.optionsSource;
      if (src == null || src.trim().isEmpty || src.startsWith('rows:')) {
        continue;
      }
      try {
        final opts = await DynamicOptionsService().fetchOptions(src);
        if (!mounted || opts.isEmpty) continue;
        setState(() => _cellOptions[c.fieldKey] = opts);
      } catch (_) {}
    }
  }

  static List<String> _staticOptions(DynamicFieldDef c) {
    if (c.options.isNotEmpty) return c.options;
    final raw = c.fieldConfig?['options'];
    if (raw is! List) return const [];
    return [
      for (final o in raw)
        if (((o is Map ? (o['value'] ?? o['label']) : o)?.toString() ?? '')
            .trim()
            .isNotEmpty)
          (o is Map ? (o['value'] ?? o['label']) : o).toString().trim(),
    ];
  }

  List<String> _optionsOf(DynamicFieldDef c) {
    final s = _staticOptions(c);
    return s.isNotEmpty ? s : (_cellOptions[c.fieldKey] ?? const []);
  }

  // Register look, from the app theme
  static const Color _lineColor = Color(0xFFECEFF1);
  static const Color _stripe = Color(0xFFFAFBFF);
  static const Color _tint = Color(0xFFF5F7FF);
  static const Color _chip = Color(0xFFE8EAF6);
  static const Color _muted = Color(0xFF90A4AE);
  static const Color _lockedBg = Color(0xFFF8FAFC);
  static const double _lineHeight = 40;
  static const double _numberWidth = 40;
  static const double _actionWidth = 34;

  bool _isSum(DynamicFieldDef c) => c.fieldConfig?['sum_value'] == true;

  /// Narrowest a column may be: its header and its longest option fit
  double _minWidth(DynamicFieldDef c) {
    final w = c.fieldConfig?['width'];
    if (w is num && w > 0) return w.toDouble();
    // The header may take two lines: it needs its longest word, or half of it
    final label = _shortLabel(c.fieldLabel);
    final longestWord =
        label.split(' ').fold<int>(0, (m, w) => w.length > m ? w.length : m);
    final halfLabel = (label.length / 2).ceil();
    final header =
        (longestWord > halfLabel ? longestWord : halfLabel) * 7.2 + 20;
    double body;
    switch (c.fieldType) {
      case 'checkbox':
        body = 56;
        break;
      case 'number':
        body = 110;
        break;
      case 'date':
        body = 136;
        break;
      case 'dropdown':
        final longest =
            _optionsOf(c).fold<int>(0, (m, o) => o.length > m ? o.length : m);
        body = (longest * 7.4 + 54).clamp(118, 260).toDouble();
        break;
      case 'multi_select':
        body = 180;
        break;
      default:
        body = 150;
    }
    return header > body ? header : body;
  }

  /// Row indexes by type, and the types in the order of the type list; rows
  /// with no type (saved before the list had a type) come last
  (List<String>, Map<String, List<int>>) _typeGroups() {
    final byType = <String, List<int>>{};
    for (var i = 0; i < _rows.length; i++) {
      byType.putIfAbsent(_rowType(_rows[i]), () => []).add(i);
    }
    final order = <String>[
      ..._typeOptions.where(byType.containsKey),
      ...byType.keys.where((t) => t.isNotEmpty && !_typeOptions.contains(t)),
      if (byType.containsKey('')) '',
    ];
    return (order, byType);
  }

  /// Recovered Property in its own tab: every stolen item is a line
  Widget _buildRecoveryOnlyLayout() {
    final (order, byType) = _typeGroups();
    final source = widget.fieldDef.fieldLabel;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'No ${source.toLowerCase()} added yet. Items added under '
                '$source appear here.',
                key: const ValueKey('by_type_recovery_empty'),
                style: GoogleFonts.poppins(
                    fontSize: 12.5, color: AppColors.lightSubText),
              ),
            )
          else
            ..._buildRecoverySection(order, byType),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildByTypeLayout() {
    final typeKey = _typeFieldKey!;
    final canAdd = !widget.readOnly &&
        (widget.maxItems == null || _rows.length < widget.maxItems!);
    final (order, byType) = _typeGroups();

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_rows.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 2),
              child: Text(
                'No ${widget.fieldDef.fieldLabel.toLowerCase()} added yet',
                style: GoogleFonts.poppins(
                    fontSize: 12, color: AppColors.lightSubText),
              ),
            ),
          for (final t in order) _buildTypeGroup(t, byType[t]!),
          // Below the groups, where the last item was just filled in
          // Picking a type adds a line of that type at once
          if (canAdd)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: _tint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: AppColors.navyAccent.withValues(alpha: 0.55)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.add_circle_outline,
                      size: 18, color: AppColors.navyMid),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        key: const ValueKey('by_type_pick'),
                        value: null,
                        isExpanded: true,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded,
                            color: AppColors.navyMid),
                        hint: Text(
                          'Add ${widget.fieldDef.fieldLabel} — select type',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.navyMid),
                        ),
                        items: _typeOptions
                            .map((t) => DropdownMenuItem(
                                  value: t,
                                  child: Text(t,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.poppins(
                                          fontSize: 13,
                                          color: AppColors.lightText)),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v == null || v.isEmpty) return;
                          _addRow({typeKey: v});
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  bool _isRecovery(DynamicFieldDef c) => c.fieldConfig?['part'] == 'recovery';

  /// field_config recovered_field: the item's "Recovered" tick
  String? get _recoveredKey {
    final k =
        widget.fieldDef.fieldConfig?['recovered_field']?.toString().trim();
    return (k == null || k.isEmpty) ? null : k;
  }

  List<DynamicFieldDef> get _recoveryFields =>
      widget.childFields.where(_isRecovery).toList();

  bool _isRecovered(Map<String, dynamic> row) {
    final k = _recoveredKey;
    return k != null && _isTicked(row[k]);
  }

  double _rowRecoveredValue(Map<String, dynamic> row) {
    if (!_isRecovered(row)) return 0;
    var total = 0.0;
    for (final c in _recoveryFields) {
      if (c.fieldConfig?['recovery_value'] == true) {
        total += _amount(row[c.fieldKey]);
      }
    }
    // No Recovered Value box: a Total recovery is the stolen value
    final extent = _extentField;
    if (total == 0 &&
        extent != null &&
        row[extent.fieldKey]?.toString().trim() == _total) {
      total = _rowValue(row);
    }
    return total;
  }

  /// Stolen items record their recovery in their own line: a three-step
  /// track (Stolen › Recovered › Returned) and, once recovered, one slim
  /// line of recovery details under the item
  bool get _recoveryInline =>
      _recoveryFields.isNotEmpty &&
      _recoveredKey != null &&
      !widget.recoveryOnly;

  DynamicFieldDef? get _recoveredTick =>
      _recoveryFields.where((c) => c.fieldKey == _recoveredKey).firstOrNull;

  /// The recovery tick that is not "Recovered" (Returned to Owner): the
  /// track's last step
  DynamicFieldDef? get _returnedTick => _recoveryFields
      .where((c) => c.fieldType == 'checkbox' && c.fieldKey != _recoveredKey)
      .firstOrNull;

  /// "Recovered 1 / 2 · ₹40,000", for a type's header
  Widget _recoveryChip(String type, List<Map<String, dynamic>> rows) {
    final done = rows.where(_isRecovered).length;
    final value = rows.fold<double>(0, (s, r) => s + _rowRecoveredValue(r));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(
            text: 'Recovered ',
            style: GoogleFonts.poppins(
                fontSize: 11.5, color: AppColors.lightSubText),
          ),
          TextSpan(
            text: '$done / ${rows.length} · ${_rupees(value)}',
            style: GoogleFonts.poppins(
                fontSize: 11.5, fontWeight: FontWeight.w600, color: _ink),
          ),
        ]),
        key: ValueKey('by_type_recovered_$type'),
      ),
    );
  }

  /// The item's name and a short detail ("Gold chain · Gold"), for the
  /// Recovered Property lines
  String _itemTitle(Map<String, dynamic> row) {
    final nameKey = widget.fieldDef.fieldConfig?['name_field']?.toString();
    final name = nameKey == null ? '' : (row[nameKey]?.toString().trim() ?? '');
    final details = <String>[];
    for (final c in widget.childFields) {
      if (details.length == 2) break;
      if (c.fieldKey == nameKey || c.fieldKey == _typeFieldKey) continue;
      if (_isRecovery(c) || _isSum(c) || c.fieldType == 'checkbox') continue;
      if (c.fieldType == 'date' || c.fieldType == 'number') continue;
      if (!_isChildVisibleInRow(c, row)) continue;
      final v = row[c.fieldKey];
      final s = v is List ? v.join(', ') : (v?.toString().trim() ?? '');
      if (s.isNotEmpty && s != name) details.add(s);
    }
    final detail = details.join(' ');
    if (name.isEmpty) return detail.isEmpty ? '—' : detail;
    return detail.isEmpty ? name : '$name · $detail';
  }

  _GridCol _fieldCol(DynamicFieldDef c,
          {bool Function(Map<String, dynamic>)? enabled}) =>
      _GridCol(
        label: _shortLabel(c.fieldLabel),
        min: _minWidth(c),
        grow: c.fieldType != 'checkbox',
        align: c.fieldType == 'checkbox'
            ? TextAlign.center
            : (_isSum(c) || c.fieldConfig?['recovery_value'] == true)
                ? TextAlign.end
                : TextAlign.start,
        cell: (index, row) {
          if (!_isChildVisibleInRow(c, row)) return const SizedBox.shrink();
          final cell = _byTypeCell(index, row, c);
          if (enabled == null || enabled(row)) return cell;
          // Not recovered yet: the details wait for the tick
          return IgnorePointer(child: Opacity(opacity: 0.35, child: cell));
        },
      );

  Widget _groupCard({
    required Key key,
    required String title,
    required int count,
    required Widget trailing,
    required Widget table,
  }) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final header = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(width: 3, color: AppColors.navyMid),
          Expanded(
            child: Container(
              color: _tint,
              padding: const EdgeInsets.fromLTRB(11, 7, 10, 7),
              child: Row(
                children: [
                  Expanded(
                    child: Row(children: [
                      Flexible(
                        child: Text(
                          title,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.navyMid),
                        ),
                      ),
                      // On a phone the type name needs the room
                      if (!narrow) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 1),
                          decoration: BoxDecoration(
                              color: _chip,
                              borderRadius: BorderRadius.circular(99)),
                          child: Text(
                            '$count ${count == 1 ? 'item' : 'items'}',
                            style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: AppColors.navyLight),
                          ),
                        ),
                      ],
                    ]),
                  ),
                  const SizedBox(width: 8),
                  trailing,
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return Container(
      key: key,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const Divider(height: 1, thickness: 1, color: AppColors.lightBorder),
          table,
        ],
      ),
    );
  }

  Widget _buildTypeGroup(String type, List<int> indexes) {
    if (_recoveryInline) return _buildItemCardGroup(type, indexes);
    final rows = [for (final i in indexes) _rows[i]];
    final columns = _groupColumns(type, rows);
    final groupTotal = rows.fold<double>(0, (s, r) => s + _rowValue(r));
    final canAddRow = !widget.readOnly &&
        type.isNotEmpty &&
        (widget.maxItems == null || _rows.length < widget.maxItems!);

    return _groupCard(
      key: ValueKey('by_type_group_$type'),
      title: type.isEmpty ? 'Type not selected' : type,
      count: rows.length,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _rupees(groupTotal),
            key: ValueKey('by_type_subtotal_$type'),
            style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.navyDark),
          ),
          if (canAddRow) ...[
            const SizedBox(width: 10),
            SizedBox(
              height: 28,
              child: ElevatedButton.icon(
                key: ValueKey('by_type_add_row_$type'),
                onPressed: () => _addRow({_typeFieldKey!: type}),
                icon: const Icon(Icons.add, size: 14),
                label: Text('Add',
                    style: GoogleFonts.poppins(
                        fontSize: 12, fontWeight: FontWeight.w500)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navyMid,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6)),
                ),
              ),
            ),
          ],
        ],
      ),
      table: _gridTable([for (final c in columns) _fieldCol(c)], indexes,
          removable: !widget.readOnly),
    );
  }

  /// A type whose items track their recovery, compact and in the app's navy:
  /// a tinted header (navy bar on the left); one item keeps its status pill
  /// and bin in that header, several items get a slim numbered line each.
  /// Once recovered, an item's recovery fields follow in one tinted line.
  Widget _buildItemCardGroup(String type, List<int> indexes) {
    final rows = [for (final i in indexes) _rows[i]];
    final columns = _groupColumns(type, rows);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final single = indexes.length == 1;
    final canAddRow = !widget.readOnly &&
        type.isNotEmpty &&
        (widget.maxItems == null || _rows.length < widget.maxItems!);

    final title = Text(
      type.isEmpty ? 'Type not selected' : type,
      overflow: TextOverflow.ellipsis,
      style: GoogleFonts.poppins(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: AppColors.navyMid),
    );
    final count = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration:
          BoxDecoration(color: _chip, borderRadius: BorderRadius.circular(99)),
      child: Text(
        '${rows.length} ${rows.length == 1 ? 'item' : 'items'}',
        style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: AppColors.navyLight),
      ),
    );
    final add = !canAddRow
        ? null
        : SizedBox(
            height: 28,
            child: ElevatedButton.icon(
              key: ValueKey('by_type_add_row_$type'),
              onPressed: () => _addRow({_typeFieldKey!: type}),
              icon: const Icon(Icons.add, size: 14),
              label: Text('Add',
                  style: GoogleFonts.poppins(
                      fontSize: 12, fontWeight: FontWeight.w500)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navyMid,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6)),
              ),
            ),
          );
    final folded = _foldedTypes.contains(type);
    final bin = single && !folded ? _removeButton(indexes.first) : null;
    final fold = InkWell(
      key: ValueKey('by_type_fold_$type'),
      customBorder: const CircleBorder(),
      onTap: () => setState(() {
        if (!_foldedTypes.remove(type)) _foldedTypes.add(type);
      }),
      child: Tooltip(
        message: folded ? 'Show items' : 'Hide items',
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Icon(
              folded
                  ? Icons.keyboard_arrow_right_rounded
                  : Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: AppColors.navyMid),
        ),
      ),
    );
    final showChip = !single || folded;

    Widget fitLeft(Widget w) => Align(
        alignment: Alignment.centerLeft,
        child: FittedBox(fit: BoxFit.scaleDown, child: w));

    // A phone puts the recovered count on a second line
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            fold,
            const SizedBox(width: 4),
            // The name and count take the room, so Add and the (red) bin sit
            // at the end of the line
            Expanded(
              child: Row(
                children: [
                  Flexible(child: title),
                  if (!narrow) ...[const SizedBox(width: 8), count],
                ],
              ),
            ),
            if (showChip && !narrow) _recoveryChip(type, rows),
            if (add != null) ...[const SizedBox(width: 8), add],
            if (bin != null) ...[const SizedBox(width: 6), bin],
          ],
        ),
        if (narrow && showChip) ...[
          const SizedBox(height: 6),
          fitLeft(_recoveryChip(type, rows)),
        ],
      ],
    );

    return Container(
      key: ValueKey('by_type_group_$type'),
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 3, color: AppColors.navyMid),
                Expanded(
                  child: Container(
                    color: _tint,
                    padding: const EdgeInsets.fromLTRB(11, 7, 10, 7),
                    child: header,
                  ),
                ),
              ],
            ),
          ),
          if (!folded) ...[
            const Divider(
                height: 1, thickness: 1, color: AppColors.lightBorder),
            for (var n = 0; n < indexes.length; n++)
              // Several items: one line each, the open one in full
              if (single || indexes[n] == _openItem)
                KeyedSubtree(
                  key: single ? null : _openItemKey,
                  child: _itemBody(n, indexes[n], columns,
                      single: single, last: n == indexes.length - 1),
                )
              else
                _itemSummary(n, indexes[n], last: n == indexes.length - 1),
          ],
        ],
      ),
    );
  }

  /// A closed item of a several-item group: number, name, value and
  /// status on one line; tapping it opens the item
  Widget _itemSummary(int n, int index, {required bool last}) {
    final row = _rows[index];
    final recovered = _isRecovered(row);
    final returned = _isReturned(row);
    final value = _rowValue(row);
    final (label, bg, fg, line) = returned
        ? ('Returned', AppColors.navyMid, Colors.white, AppColors.navyMid)
        : recovered
            ? ('Recovered', _chip, AppColors.navyMid, _chip)
            : (
                'Stolen',
                Colors.white,
                AppColors.lightSubText,
                AppColors.lightBorder
              );
    final title = _itemTitle(row);
    return InkWell(
      key: ValueKey('by_type_summary_$index'),
      onTap: () => setState(() => _openItem = index),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: n.isOdd ? _stripe : Colors.white,
          border:
              last ? null : const Border(bottom: BorderSide(color: _lineColor)),
        ),
        child: Row(
          children: [
            Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration:
                  const BoxDecoration(color: _chip, shape: BoxShape.circle),
              child: Text('${n + 1}',
                  style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: AppColors.navyMid)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title == '—' ? 'Not filled yet' : title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: title == '—' ? _muted : AppColors.navyDark)),
            ),
            if (value > 0) ...[
              const SizedBox(width: 10),
              Text(_rupees(value),
                  style: GoogleFonts.poppins(
                      fontSize: 12.5, color: AppColors.navyDark)),
            ],
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: line),
              ),
              child: Text(label,
                  style: GoogleFonts.poppins(
                      fontSize: 11, fontWeight: FontWeight.w500, color: fg)),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.keyboard_arrow_down_rounded,
                size: 20, color: _muted),
          ],
        ),
      ),
    );
  }

  static const Color _ink = AppColors.navyMid;

  Widget? _removeButton(int index) => widget.readOnly
      ? null
      : InkWell(
          key: ValueKey('by_type_remove_$index'),
          customBorder: const CircleBorder(),
          onTap: () => _removeRow(index),
          child: const Tooltip(
            message: 'Remove',
            child: Padding(
              padding: EdgeInsets.all(5),
              child: Icon(Icons.delete_outline,
                  size: 17, color: AppColors.dangerRed),
            ),
          ),
        );

  /// One item: (several items only) a numbered line with its status pill,
  /// then its fields, then its recovery line once recovered. Every item's
  /// fields keep their labels.
  Widget _itemBody(int n, int index, List<DynamicFieldDef> columns,
      {required bool single, required bool last}) {
    final row = _rows[index];
    final shown = columns.where((c) => _isChildVisibleInRow(c, row)).toList();
    // field_config panel "<name>": those fields share one box, where the
    // first of them would be, that drops down a panel to fill them
    final panels = <String, List<DynamicFieldDef>>{};
    for (final c in shown) {
      if (_panelOf(c) case final p?) panels.putIfAbsent(p, () => []).add(c);
    }
    final fields = <Widget>[];
    for (final c in shown) {
      if (_panelOf(c) case final p?) {
        if (panels[p]!.first == c) {
          fields.add(_panelBox(index, row, p, panels[p]!));
        }
      } else if (_pickerFor(c, row) case final picker?) {
        fields.add(_animalField(index, row, c, picker));
      } else {
        fields.add(_compactField(index, row, c));
      }
    }
    // Recovered and Returned: boxes in the same line that drop down
    // their details
    if (_recoveredTick != null) fields.add(_recoveredBox(index, row));
    if (_returnFields.isNotEmpty) fields.add(_returnedBox(index, row));
    return Container(
      key: ValueKey('by_type_item_$index'),
      padding: EdgeInsets.fromLTRB(12, single ? 10 : 8, 12, 10),
      decoration: BoxDecoration(
        border:
            last ? null : const Border(bottom: BorderSide(color: _lineColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!single) ...[
            Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration:
                      const BoxDecoration(color: _chip, shape: BoxShape.circle),
                  child: Text('${n + 1}',
                      style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppColors.navyMid)),
                ),
                const SizedBox(width: 10),
                const Spacer(),
                InkWell(
                  key: ValueKey('by_type_close_$index'),
                  customBorder: const CircleBorder(),
                  onTap: () => setState(() => _openItem = null),
                  child: const Tooltip(
                    message: 'Close',
                    child: Padding(
                      padding: EdgeInsets.all(5),
                      child: Icon(Icons.keyboard_arrow_up_rounded,
                          size: 20, color: AppColors.navyMid),
                    ),
                  ),
                ),
                if (_removeButton(index) case final b?) b,
              ],
            ),
            const SizedBox(height: 6),
          ],
          // Five or fewer (e.g. Name, Metal, Value, Recovered, Returned),
          // or six with a panel box (a vehicle's Detail): one line, the
          // boxes a little narrower
          fields.length <= 5
              ? _fieldGrid(fields, max: 5, minWidth: 150)
              : panels.isNotEmpty && fields.length <= 6
                  ? _fieldGrid(fields, max: 6, minWidth: 120)
                  : _fieldGrid(fields),
        ],
      ),
    );
  }

  /// Fields side by side, as many to a line as the width allows
  Widget _fieldGrid(List<Widget> fields,
          {int max = 4, double minWidth = 190}) =>
      LayoutBuilder(builder: (_, c) {
        const gap = 10.0;
        var per = ((c.maxWidth + gap) / (minWidth + gap)).floor().clamp(1, max);
        if (fields.isNotEmpty && fields.length < per) per = fields.length;
        // A hair under the exact share, so rounding never pushes the last
        // box onto a line of its own
        final w = ((c.maxWidth - gap * (per - 1)) / per).floorToDouble();
        return Wrap(
          spacing: gap,
          runSpacing: 8,
          children: [for (final f in fields) SizedBox(width: w, child: f)],
        );
      });

  /// field_config {"type_labels": {"<row type>": "<label>"}}: the field's
  /// label for rows of that type (e.g. "Name of Property / Ornaments" on a
  /// Precious Metal row), its own label otherwise
  String _labelForRow(DynamicFieldDef c, Map<String, dynamic> row) {
    final labels = c.fieldConfig?['type_labels'];
    if (labels is Map) {
      final l = labels[_rowType(row)]?.toString().trim() ?? '';
      if (l.isNotEmpty) return l;
    }
    return c.fieldLabel;
  }

  /// A 34px bordered box, with a small bold label over it when [label];
  /// "Count of Notes (e.g. 500 × 80)": the example becomes the hint
  Widget _compactField(int index, Map<String, dynamic> row, DynamicFieldDef c,
      {bool label = true,
      String keyPrefix = 'by_type_cell',
      String? hint,
      double boxHeight = 34}) {
    final full = _shortLabel(_labelForRow(c, row));
    final eg = RegExp(r'\s*\(\s*e\.?\s*g\.?\s*,?\s*([^)]*)\)?\s*$',
            caseSensitive: false)
        .firstMatch(full);
    final shown = eg == null ? full : full.substring(0, eg.start).trim();
    final cell = _byTypeCell(index, row, c,
        framed: true,
        keyPrefix: keyPrefix,
        hint: hint ?? (eg == null ? null : 'e.g. ${eg.group(1)!.trim()}'));
    final boxed = const {
      'checkbox',
      'dropdown',
      'date',
      'text',
      'textarea',
      'number',
      'mobile',
      'email',
      'aadhaar',
      'pan',
      'year',
    }.contains(c.fieldType);
    final box = !boxed
        ? cell
        : Container(
            height: boxHeight,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: AppColors.lightBorder),
            ),
            child: cell,
          );
    if (!label) return Tooltip(message: full, child: box);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The full label (with its example) on hover
        Tooltip(
          message: full,
          child: Text(shown.isEmpty ? full : shown,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyDark)),
        ),
        const SizedBox(height: 4),
        box,
      ],
    );
  }

  // ── Animal picker (field_config type_pickers) ──────────────────────────

  /// field_config {"type_pickers": {"<row type>": {"choices": [[animal,
  /// [male, female, young]], ...], "other": true}}}: on rows of that type
  /// the field is an animal picker instead of a text box
  Map<String, dynamic>? _pickerFor(
      DynamicFieldDef c, Map<String, dynamic> row) {
    final p = c.fieldConfig?['type_pickers'];
    if (p is! Map) return null;
    final v = p[_rowType(row)];
    return v is Map ? Map<String, dynamic>.from(v) : null;
  }

  /// [animal, [words]] entries; a plain string ("Laptops") is an item of its
  /// own, with no words
  static List<(String, List<String>)> _pickerChoices(
      Map<String, dynamic> picker) {
    final raw = picker['choices'];
    return [
      if (raw is List)
        for (final e in raw)
          if (e is List && e.length == 2 && e[1] is List)
            (e[0].toString(), [for (final w in e[1] as List) w.toString()])
          else if (e is String && e.trim().isNotEmpty)
            (e.trim(), const <String>[]),
    ];
  }

  /// Items whose picker has Other chosen (before anything is typed)
  final Set<int> _animalOther = {};

  /// A dropdown: one line per animal of its Male / Female / Young words
  /// (one pick, saved as "Cattle · Cow"), and Other, which opens a box to
  /// type any animal (saved as typed)
  Widget _animalField(int index, Map<String, dynamic> row, DynamicFieldDef c,
      Map<String, dynamic> picker) {
    final choices = _pickerChoices(picker);
    final value = row[c.fieldKey]?.toString().trim() ?? '';
    final known = {
      for (final (a, ws) in choices)
        if (ws.isEmpty)
          a
        else
          for (final w in ws) '$a · $w'
    };
    // Plain items ("Laptops"), one row each under the animal lines
    final plain = [
      for (final (a, ws) in choices)
        if (ws.isEmpty) a
    ];
    final isOther = _animalOther.contains(index) ||
        (value.isNotEmpty && !known.contains(value));
    // "other_label": the Other button's name (e.g. "Other (type)")
    final otherLabel = picker['other_label']?.toString() ?? 'Other';
    // Only plain items (electronics, wires, vehicles): a simple list, one
    // row each, Other a row too
    final simple = choices.every((ch) => ch.$2.isEmpty);
    // A small list (e.g. Cash notes): "columns" items to a line,
    // "panel_width" a fixed narrow width under the box's left edge,
    // "row_height" shorter rows
    final columns = switch (picker['columns']) {
      final int n when n > 1 => n,
      _ => 1,
    };
    final fixedWidth = switch (picker['panel_width']) {
      final num w when w > 0 => w.toDouble(),
      _ => null,
    };
    final rowHeight = switch (picker['row_height']) {
      final num h when h >= 20 => h.toDouble(),
      _ => 28.0,
    };
    final shown = value.isNotEmpty ? value : (isOther ? otherLabel : 'Select');
    final filled = value.isNotEmpty || isOther;

    // One row of the simple list: the picked one shaded, with a tick
    Widget listRow(
        {required Key key,
        required String text,
        required bool on,
        required VoidCallback? onTap,
        IconData? lead}) {
      final fg = on ? AppColors.navyMid : AppColors.navyDark;
      return InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(columns > 1 ? 5 : 0),
        child: Container(
          height: rowHeight,
          padding: EdgeInsets.symmetric(horizontal: columns > 1 ? 7 : 10),
          decoration: BoxDecoration(
            color: on ? _chip : null,
            borderRadius: BorderRadius.circular(columns > 1 ? 5 : 0),
          ),
          child: Row(
            children: [
              if (lead != null) ...[
                Icon(lead, size: 14, color: on ? fg : AppColors.lightSubText),
                const SizedBox(width: 6),
              ],
              // A long name cut to the box's width shows in full on hover
              Expanded(
                child: Tooltip(
                  message: text,
                  waitDuration: const Duration(milliseconds: 400),
                  child: Text(text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                          color: lead != null && !on
                              ? AppColors.lightSubText
                              : fg)),
                ),
              ),
              if (on && lead == null)
                const Icon(Icons.check_rounded,
                    size: 15, color: AppColors.navyMid),
            ],
          ),
        ),
      );
    }

    void pick(String saved, VoidCallback close) {
      final on = value == saved;
      _animalOther.remove(index);
      _setCell(index, c, on ? null : saved);
      close();
    }

    void toggleOther() {
      if (isOther) {
        // Other off: what was typed goes too
        _animalOther.remove(index);
        _rowControllers['${index}_${c.fieldKey}__other']?.clear();
        _setCell(index, c, null);
      } else {
        _animalOther.add(index);
        _setCell(index, c, null);
      }
    }

    // [word] null: a plain item, saved as its own name
    Widget chip(String animal, String? word, VoidCallback close) {
      final saved = word == null ? animal : '$animal · $word';
      final on = value == saved;
      return InkWell(
        key: ValueKey(word == null
            ? 'animal_${index}_$animal'
            : 'animal_${index}_${animal}_$word'),
        borderRadius: BorderRadius.circular(6),
        onTap: widget.readOnly ? null : () => pick(saved, close),
        child: Tooltip(
          message: saved,
          child: Container(
            height: 28,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: on ? const Color(0xFFE8F5E9) : Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                  color: on ? const Color(0xFFA5D6A7) : AppColors.lightBorder),
            ),
            child: Text(word ?? animal,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                    color: on ? const Color(0xFF2E7D32) : AppColors.navyDark)),
          ),
        ),
      );
    }

    return _DropBox(
      key: ValueKey('animal_box_${index}_${c.fieldKey}'),
      panelWidth: fixedWidth ?? 330,
      // A simple list: as wide as its box, like a standard dropdown; a
      // narrow one keeps its width and starts at the box's left edge
      matchBoxWidth: simple && fixedWidth == null,
      alignLeft: simple && fixedWidth != null,
      onClosed: () => setState(() {}),
      box: (open, toggle) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_shortLabel(_labelForRow(c, row)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyDark)),
          const SizedBox(height: 4),
          InkWell(
            key: ValueKey('animal_open_$index'),
            borderRadius: BorderRadius.circular(7),
            onTap: toggle,
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                    color: open ? AppColors.navyMid : AppColors.lightBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(shown,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                            fontSize: 12.5,
                            color: filled ? AppColors.navyDark : _muted)),
                  ),
                  Icon(
                      open
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: AppColors.navyMid),
                ],
              ),
            ),
          ),
        ],
      ),
      panel: (close) => Container(
        key: ValueKey('animal_panel_$index'),
        padding: simple
            ? const EdgeInsets.symmetric(vertical: 3)
            : const EdgeInsets.all(4),
        clipBehavior: simple ? Clip.antiAlias : Clip.none,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(simple ? 7 : 10),
          border: Border.all(color: AppColors.lightBorder),
          boxShadow: const [
            BoxShadow(
                color: Color(0x1F000000), blurRadius: 18, offset: Offset(0, 6)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (animal, words) in choices)
              if (words.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      for (final w in words)
                        Expanded(
                          child: Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 2.5),
                            child: chip(animal, w, close),
                          ),
                        ),
                    ],
                  ),
                ),
            // Plain items: one row each (or "columns" to a line), the
            // picked one ticked
            for (var i = 0; i < plain.length; i += columns)
              if (columns == 1)
                listRow(
                  key: ValueKey('animal_${index}_${plain[i]}'),
                  text: plain[i],
                  on: value == plain[i],
                  onTap: widget.readOnly ? null : () => pick(plain[i], close),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Row(
                    children: [
                      for (var j = i; j < i + columns; j++)
                        Expanded(
                          child: j < plain.length
                              ? listRow(
                                  key: ValueKey('animal_${index}_${plain[j]}'),
                                  text: plain[j],
                                  on: value == plain[j],
                                  onTap: widget.readOnly
                                      ? null
                                      : () => pick(plain[j], close),
                                )
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
                ),
            if (picker['other'] == true) ...[
              Divider(height: simple ? 7 : 10, color: AppColors.lightBorder),
              if (simple)
                listRow(
                  key: ValueKey('animal_other_$index'),
                  text: otherLabel,
                  on: isOther,
                  lead: Icons.edit_outlined,
                  onTap: widget.readOnly ? null : toggleOther,
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2.5),
                  child: InkWell(
                    key: ValueKey('animal_other_$index'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: widget.readOnly ? null : toggleOther,
                    child: Container(
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isOther ? const Color(0xFFE8F5E9) : Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                            color: isOther
                                ? const Color(0xFFA5D6A7)
                                : AppColors.lightBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.edit_outlined,
                              size: 14,
                              color: isOther
                                  ? const Color(0xFF2E7D32)
                                  : AppColors.navyMid),
                          const SizedBox(width: 5),
                          Text(otherLabel,
                              style: GoogleFonts.poppins(
                                  fontSize: 11.5,
                                  fontWeight: isOther
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: isOther
                                      ? const Color(0xFF2E7D32)
                                      : AppColors.navyDark)),
                        ],
                      ),
                    ),
                  ),
                ),
              if (isOther)
                Padding(
                  padding: simple
                      ? const EdgeInsets.fromLTRB(6, 4, 6, 3)
                      : const EdgeInsets.fromLTRB(2.5, 5, 2.5, 2),
                  child: SizedBox(
                    height: 32,
                    child: TextField(
                      key: ValueKey('animal_other_text_$index'),
                      autofocus: value.isEmpty,
                      readOnly: widget.readOnly,
                      controller:
                          _getController(index, '${c.fieldKey}__other', value),
                      onChanged: (t) => _updateRowField(
                          index, c.fieldKey, t.trim().isEmpty ? null : t),
                      onSubmitted: (_) => close(),
                      style: GoogleFonts.poppins(
                          fontSize: 12.5, color: AppColors.navyDark),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: picker['other_hint']?.toString() ??
                            'Type the animal (e.g. Camel, female)',
                        hintStyle:
                            GoogleFonts.poppins(fontSize: 12, color: _muted),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 8),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide:
                                const BorderSide(color: AppColors.lightBorder)),
                        enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide:
                                const BorderSide(color: AppColors.lightBorder)),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Recovered / Returned: boxes in the item's line that drop down ──────

  /// field_config return: true marks the return fields (Returned to Owner,
  /// Other (type)); without it, the recovery tick that is not Recovered
  List<DynamicFieldDef> get _returnFields {
    final marked =
        _recoveryFields.where((c) => c.fieldConfig?['return'] == true).toList();
    if (marked.isNotEmpty) return marked;
    final t = _returnedTick;
    return t == null ? const [] : [t];
  }

  /// Recovery Date, Recovered From, Recovered Value: the Recovered box's
  /// dropdown
  List<DynamicFieldDef> get _recoveryDetailFields {
    final ret = _returnFields.map((c) => c.fieldKey).toSet();
    final extent = _extentField?.fieldKey;
    final note = _extentNoteField?.fieldKey;
    return _recoveryFields
        .where((c) =>
            c.fieldKey != _recoveredKey &&
            c.fieldKey != extent &&
            c.fieldKey != note &&
            !ret.contains(c.fieldKey))
        .toList();
  }

  /// field_config extent_note: true: what was recovered, typed in a box
  /// that opens under the Totally / Partially recovered tick
  DynamicFieldDef? get _extentNoteField => _recoveryFields
      .where((c) => c.fieldConfig?['extent_note'] == true)
      .firstOrNull;

  /// field_config extent: true: Total / Partial, drawn as two ticks
  DynamicFieldDef? get _extentField => _recoveryFields
      .where((c) => c.fieldConfig?['extent'] == true)
      .firstOrNull;

  static const _total = 'Total', _partial = 'Partial';

  /// "Totally recovered" | "Partially recovered": ticking one hides the
  /// other; unticking shows both again
  Widget _extentTicks(int index, Map<String, dynamic> row, DynamicFieldDef c) {
    final v = row[c.fieldKey]?.toString().trim() ?? '';
    Widget tick(String value, String label) {
      final on = v == value;
      return InkWell(
        key: ValueKey('drop_extent_${index}_$value'),
        borderRadius: BorderRadius.circular(7),
        onTap: widget.readOnly
            ? null
            : () {
                // Tick taken off: what was typed under it goes too
                final note = _extentNoteField;
                if (on && note != null) _clearFields(index, [note]);
                // Totally recovered: the box under it takes the item's
                // Value (₹), still editable
                final stolen = _rowValue(row);
                if (!on &&
                    value == _total &&
                    note != null &&
                    stolen > 0 &&
                    !_filled(row, note)) {
                  final text = _rupees(stolen);
                  row[note.fieldKey] = text;
                  _rowControllers['${index}_${note.fieldKey}']?.text = text;
                }
                _setCell(index, c, on ? null : value);
              },
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: on ? const Color(0xFFE8F5E9) : Colors.white,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
                color: on ? const Color(0xFFA5D6A7) : AppColors.lightBorder),
          ),
          child: Row(
            children: [
              Icon(
                  on
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  size: 17,
                  color: on ? const Color(0xFF2E7D32) : _muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                        color:
                            on ? const Color(0xFF2E7D32) : AppColors.navyDark)),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(_shortLabel(c.fieldLabel),
                style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navyDark)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (v != _partial) tick(_total, 'Totally recovered'),
              if (v.isEmpty) const SizedBox(height: 5),
              if (v != _total) tick(_partial, 'Partially recovered'),
              // Ticked: a box under it for the recovered value (Total
              // fills in the item's Value)
              if (v.isNotEmpty && _extentNoteField != null) ...[
                const SizedBox(height: 5),
                _compactField(index, row, _extentNoteField!,
                    label: false,
                    keyPrefix: 'drop_cell',
                    boxHeight: 30,
                    hint: 'Recovered value (₹)'),
              ],
            ],
          ),
        ),
      ],
    );
  }

  bool _filled(Map<String, dynamic> row, DynamicFieldDef c) =>
      c.fieldType == 'checkbox'
          ? _isTicked(row[c.fieldKey])
          : (row[c.fieldKey]?.toString().trim() ?? '').isNotEmpty;

  /// Returned to Owner ticked, or who it went to typed in
  bool _isReturned(Map<String, dynamic> row) =>
      _returnFields.any((c) => _filled(row, c));

  void _clearFields(int index, List<DynamicFieldDef> fields) {
    for (final c in fields) {
      _rows[index].remove(c.fieldKey);
      _rowControllers['${index}_${c.fieldKey}']?.clear();
    }
  }

  static String _shortDate(dynamic v) {
    final d = DateTime.tryParse(v?.toString() ?? '');
    if (d != null) return DateFormat('d MMM yyyy').format(d);
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? 'Recovered' : s;
  }

  /// The Recovered box's own fields (date, from, Total / Partial and its
  /// box): filling any of them marks the item recovered
  List<DynamicFieldDef> get _recoveryPanelFields => [
        ..._recoveryDetailFields,
        if (_extentField case final e?) e,
        if (_extentNoteField case final n?) n,
      ];

  /// Saved as it is typed: the item is recovered while any of the Recovered
  /// box's fields is filled
  void _syncRecovered(int index) {
    final k = _recoveredKey;
    if (k == null || !_recoveryInline || index >= _rows.length) return;
    final row = _rows[index];
    final any = _recoveryPanelFields.any((c) => _filled(row, c));
    if (_isTicked(row[k]) != any) row[k] = any;
  }

  Widget _recoveredBox(int index, Map<String, dynamic> row) {
    final tick = _recoveredTick!;
    final details = _recoveryDetailFields
        .where((c) => _isChildVisibleInRow(c, row))
        .toList();
    final date = details.where((c) => c.fieldType == 'date').firstOrNull;
    final extent = _extentField;
    final done = _isRecovered(row);
    final how =
        extent == null ? '' : (row[extent.fieldKey]?.toString().trim() ?? '');
    final when = date == null ? '' : (row[date.fieldKey]?.toString() ?? '');
    final d = DateTime.tryParse(when);
    final whenText = d != null ? DateFormat('d MMM').format(d) : when.trim();
    return _DropBox(
      key: ValueKey('by_type_recovered_box_$index'),
      // Typing does not redraw the line: show what was saved
      onClosed: () => setState(() {}),
      box: (open, toggle) => _dropTrigger(
        index: index,
        name: 'recovered',
        label: _shortLabel(tick.fieldLabel),
        // "Total · 30 Nov"
        text: !done
            ? 'Select'
            : how.isNotEmpty
                ? [how, if (whenText.isNotEmpty) whenText].join(' · ')
                : (date == null ? 'Recovered' : _shortDate(when)),
        done: done,
        open: open,
        toggle: toggle,
        fg: const Color(0xFF2E7D32),
        bg: const Color(0xFFE8F5E9),
        line: const Color(0xFFA5D6A7),
        // Not recovered any more: its details go too
        untick: () {
          _clearFields(index, _recoveryPanelFields);
          _setCell(index, tick, false);
        },
      ),
      panel: (close) => _dropPanel(
        index: index,
        name: 'recovered',
        title: 'Recovery details',
        icon: Icons.undo_rounded,
        color: const Color(0xFF2E7D32),
        fields: [
          for (final c in details)
            _dropRow(index, row, c,
                hint: c.fieldType == 'text' ? 'Name' : null),
          if (extent != null) _extentTicks(index, row, extent),
        ],
        onClose: close,
      ),
    );
  }

  Widget _returnedBox(int index, Map<String, dynamic> row) {
    final fields =
        _returnFields.where((c) => _isChildVisibleInRow(c, row)).toList();
    final owner = fields.where((c) => c.fieldType == 'checkbox').firstOrNull;
    final other = fields.where((c) => c.fieldType != 'checkbox').firstOrNull;
    final done = _isReturned(row);
    final typed =
        other == null ? '' : (row[other.fieldKey]?.toString().trim() ?? '');
    return _DropBox(
      key: ValueKey('by_type_returned_box_$index'),
      onClosed: () => setState(() {}),
      box: (open, toggle) => _dropTrigger(
        index: index,
        name: 'returned',
        label: 'Returned',
        text: !done
            ? 'Select'
            : (owner != null && _isTicked(row[owner.fieldKey]))
                ? 'To owner'
                : typed,
        done: done,
        open: open,
        toggle: toggle,
        fg: AppColors.navyMid,
        bg: _chip,
        line: const Color(0xFF9FA8DA),
        untick: () => setState(() {
          _clearFields(index, fields);
          widget.onChanged?.call(List.from(_rows));
        }),
      ),
      panel: (close) => _dropPanel(
        index: index,
        name: 'returned',
        title: 'Return details',
        icon: Icons.how_to_reg_outlined,
        color: AppColors.navyMid,
        // One answer at a time: Returned to Owner ticked hides Other
        // (type); something typed in Other hides the tick
        fields: [
          for (final c in fields)
            if (!(c == other && owner != null && _filled(row, owner)) &&
                !(c == owner && other != null && _filled(row, other)))
              _dropRow(index, row, c,
                  hint: c.fieldType == 'text' ? 'Court / relative' : null),
        ],
        onClose: close,
      ),
    );
  }

  /// field_config panel: the name of the box the field is filled in
  /// (e.g. "Detail" for a vehicle's engine, chassis, registration numbers)
  static String? _panelOf(DynamicFieldDef c) {
    final p = c.fieldConfig?['panel']?.toString().trim() ?? '';
    return p.isEmpty ? null : p;
  }

  /// A panel's box in the item's line: "Select" or "2 filled"; it drops
  /// down its fields (text boxes and ticks) to fill in place
  Widget _panelBox(int index, Map<String, dynamic> row, String name,
      List<DynamicFieldDef> fields) {
    final filled = fields.where((c) => _filled(row, c)).length;
    final slug = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return _DropBox(
      key: ValueKey('by_type_${slug}_box_$index'),
      panelWidth: 320,
      // Typing does not redraw the line: show what was saved
      onClosed: () => setState(() {}),
      box: (open, toggle) => _dropTrigger(
        index: index,
        name: slug,
        label: name,
        text: filled == 0 ? 'Select' : '$filled filled',
        done: filled > 0,
        open: open,
        toggle: toggle,
        fg: AppColors.navyMid,
        bg: _chip,
        line: const Color(0xFF9FA8DA),
        untick: () => setState(() {
          _clearFields(index, fields);
          widget.onChanged?.call(List.from(_rows));
        }),
      ),
      panel: (close) => _dropPanel(
        index: index,
        name: slug,
        title: name,
        icon: Icons.list_alt_rounded,
        color: AppColors.navyMid,
        fields: [
          for (final c in fields) _dropRow(index, row, c, labelWidth: 120),
        ],
        onClose: close,
      ),
    );
  }

  /// The closed box: label over a select-like box with a tick, its value
  /// ("Select" until saved) and an arrow; the tick of a saved box clears it
  Widget _dropTrigger({
    required int index,
    required String name,
    required String label,
    required String text,
    required bool done,
    required bool open,
    required VoidCallback toggle,
    required Color fg,
    required Color bg,
    required Color line,
    required VoidCallback untick,
  }) {
    final canUntick = done && !widget.readOnly;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.navyDark)),
        const SizedBox(height: 4),
        InkWell(
          key: ValueKey('by_type_${name}_open_$index'),
          borderRadius: BorderRadius.circular(7),
          onTap: toggle,
          child: Container(
            height: 34,
            padding: const EdgeInsets.only(left: 6, right: 6),
            decoration: BoxDecoration(
              color: done ? bg : Colors.white,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                  color: open ? fg : (done ? line : AppColors.lightBorder)),
            ),
            child: Row(
              children: [
                InkWell(
                  key: ValueKey('by_type_${name}_untick_$index'),
                  customBorder: const CircleBorder(),
                  onTap: canUntick ? untick : toggle,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                        done
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        size: 18,
                        color: done ? fg : _muted),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          fontWeight: done ? FontWeight.w500 : FontWeight.w400,
                          color: done ? fg : _muted)),
                ),
                Icon(
                    open
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: done ? fg : AppColors.navyMid),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// One field of a dropdown panel: its label beside a short box
  Widget _dropRow(int index, Map<String, dynamic> row, DynamicFieldDef c,
      {String? hint, double labelWidth = 82}) {
    final label = _shortLabel(_labelForRow(c, row));
    return Row(
      key: ValueKey('drop_row_${index}_${c.fieldKey}'),
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                  fontSize: 11,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyDark)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _compactField(index, row, c,
              label: false, keyPrefix: 'drop_cell', hint: hint, boxHeight: 30),
        ),
      ],
    );
  }

  /// The dropped-down panel, kept small: title and × on one line, then one
  /// short line per field (label beside the box). Answers are saved as they
  /// are typed; a tap anywhere outside closes it.
  Widget _dropPanel({
    required int index,
    required String name,
    required String title,
    required IconData icon,
    required Color color,
    required List<Widget> fields,
    required VoidCallback onClose,
  }) {
    return Container(
      key: ValueKey('by_type_${name}_panel_$index'),
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightBorder),
        boxShadow: const [
          BoxShadow(
              color: Color(0x1F000000), blurRadius: 18, offset: Offset(0, 6)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: color)),
              ),
              InkWell(
                key: ValueKey('by_type_${name}_close_$index'),
                customBorder: const CircleBorder(),
                onTap: onClose,
                child: const Tooltip(
                  message: 'Close',
                  child: Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.close_rounded, size: 16, color: _muted),
                  ),
                ),
              ),
            ],
          ),
          for (final f in fields) ...[
            const SizedBox(height: 6),
            Padding(
                key: f.key == null ? null : ObjectKey(f.key),
                padding: const EdgeInsets.only(right: 4),
                child: f),
          ],
        ],
      ),
    );
  }

  /// Recovered Property: every stolen item is a line by itself (no Add);
  /// its name and stolen value are shown, the recovery fields are filled in
  List<Widget> _buildRecoverySection(
      List<String> order, Map<String, List<int>> byType) {
    final fields = _recoveryFields;
    if (fields.isEmpty || _rows.isEmpty) return const [];
    final title =
        widget.fieldDef.fieldConfig?['recovery_section']?.toString() ??
            'Recovered Property';
    final recovered = _rows.where(_isRecovered).length;
    final recoveredValue =
        _rows.fold<double>(0, (s, r) => s + _rowRecoveredValue(r));
    final tickKey = _recoveredKey;

    final cols = [
      _GridCol(
        label: 'Stolen Property',
        min: 190,
        grow: true,
        locked: true,
        cell: (index, row) => _lockedText(_itemTitle(row), bold: true),
      ),
      _GridCol(
        label: 'Stolen Value',
        min: 110,
        grow: false,
        locked: true,
        align: TextAlign.end,
        cell: (index, row) => _lockedText(_rupees(_rowValue(row)), end: true),
      ),
      for (final c in fields)
        _fieldCol(c, enabled: c.fieldKey == tickKey ? null : _isRecovered),
    ];

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: title,
                    style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navyDark),
                  ),
                  TextSpan(
                    text: '  · items come from ${widget.fieldDef.fieldLabel}',
                    style: GoogleFonts.poppins(
                        fontSize: 11.5, color: AppColors.lightSubText),
                  ),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Recovered $recovered of ${_rows.length} · ${_rupees(recoveredValue)}',
              key: const ValueKey('by_type_recovered_summary'),
              style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyMid),
            ),
          ],
        ),
      ),
      for (final t in order)
        _groupCard(
          key: ValueKey('by_type_recovery_group_$t'),
          title: t.isEmpty ? 'Type not selected' : t,
          count: byType[t]!.length,
          trailing: Text(
            'Stolen ${_rupees(byType[t]!.fold<double>(0, (s, i) => s + _rowValue(_rows[i])))}',
            style: GoogleFonts.poppins(
                fontSize: 12, color: AppColors.lightSubText),
          ),
          table: _gridTable(cols, byType[t]!, removable: false),
        ),
    ];
  }

  Widget _lockedText(String text, {bool bold = false, bool end = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Align(
          alignment: end ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w500 : FontWeight.w400,
                  color: bold ? AppColors.lightText : AppColors.lightSubText)),
        ),
      );

  /// Columns stretch to fill the width; a line too wide for the screen (a
  /// phone) scrolls sideways instead
  Widget _gridTable(List<_GridCol> cols, List<int> indexes,
          {required bool removable, Widget? Function(int index)? panel}) =>
      LayoutBuilder(builder: (context, constraints) {
        final mins = [for (final c in cols) c.min];
        final fixed = _numberWidth + (removable ? _actionWidth : 0);
        final needed = fixed + mins.fold<double>(0, (a, b) => a + b);
        final spare = constraints.maxWidth - needed;
        final growTotal = [
          for (var i = 0; i < cols.length; i++) cols[i].grow ? mins[i] : 0.0
        ].fold<double>(0, (a, b) => a + b);
        final widths = [
          for (var i = 0; i < cols.length; i++)
            spare > 0 && growTotal > 0 && cols[i].grow
                ? mins[i] + spare * mins[i] / growTotal
                : mins[i]
        ];
        final tableWidth = spare > 0 ? constraints.maxWidth : needed;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _gridHeader(cols, widths, removable: removable),
                for (var n = 0; n < indexes.length; n++) ...[
                  _gridLine(n, indexes[n], cols, widths,
                      removable: removable, last: n == indexes.length - 1),
                  // e.g. the recovery details of a recovered item
                  if (panel?.call(indexes[n]) case final p?) p,
                ],
              ],
            ),
          ),
        );
      });

  Widget _gridHeader(List<_GridCol> cols, List<double> widths,
      {required bool removable}) {
    final style = GoogleFonts.poppins(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: AppColors.lightSubText);
    Widget cell(double w, _GridCol c) => Container(
          width: w,
          color: c.locked ? _lockedBg : null,
          alignment: Alignment.bottomLeft,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: SizedBox(
            width: double.infinity,
            child: Text(c.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: c.align,
                style: style.copyWith(height: 1.25)),
          ),
        );
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.lightBorder)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: _numberWidth,
              alignment: Alignment.bottomCenter,
              padding: const EdgeInsets.only(bottom: 7),
              child: Text('#', style: style),
            ),
            for (var i = 0; i < cols.length; i++) cell(widths[i], cols[i]),
            if (removable) const SizedBox(width: _actionWidth),
          ],
        ),
      ),
    );
  }

  Widget _gridLine(int n, int index, List<_GridCol> cols, List<double> widths,
      {required bool removable, required bool last}) {
    final row = _rows[index];
    final bg = n.isOdd ? _stripe : Colors.white;
    final bottom = last ? BorderSide.none : const BorderSide(color: _lineColor);
    return Container(
      height: _lineHeight,
      decoration: BoxDecoration(color: bg, border: Border(bottom: bottom)),
      child: Row(
        children: [
          SizedBox(
            width: _numberWidth,
            child: Center(
              child: Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration:
                    const BoxDecoration(color: _chip, shape: BoxShape.circle),
                child: Text('${n + 1}',
                    style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppColors.navyMid)),
              ),
            ),
          ),
          for (var i = 0; i < cols.length; i++)
            Container(
              width: widths[i],
              height: _lineHeight,
              decoration: BoxDecoration(
                color: cols[i].locked ? _lockedBg : null,
                border: const Border(left: BorderSide(color: _lineColor)),
              ),
              child: cols[i].cell(index, row),
            ),
          if (removable)
            SizedBox(
              width: _actionWidth,
              child: Center(
                child: InkWell(
                  key: ValueKey('by_type_remove_$index'),
                  customBorder: const CircleBorder(),
                  onTap: () => _removeRow(index),
                  child: const Tooltip(
                    message: 'Remove',
                    child: Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(Icons.delete_outline,
                          size: 18, color: AppColors.dangerRed),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// A ticked box is Yes, an empty one No (saved as "Yes" / "No")
  static bool _isTicked(dynamic v) {
    if (v is bool) return v;
    final s = v?.toString().trim().toLowerCase() ?? '';
    return s == 'yes' || s == 'true' || s == '1';
  }

  static const Map<String, Color> _metalDots = {
    'gold': AppColors.goldPrimary,
    'silver': Color(0xFFB0BEC5),
    'platinum': Color(0xFF78909C),
  };

  /// A plain amount: "₹500", "2", "1,000" (not "USD 100" or "80 notes")
  static final RegExp _plainAmount = RegExp(r'^\s*₹?\s*\d[\d,]*(\.\d+)?\s*$');

  /// field_config product_of: [key, key]: the field fills itself with the
  /// product of those fields of the line (Cash: note value × count, e.g.
  /// ₹5 × 2 = ₹10) once each holds a plain amount; otherwise it is left as
  /// typed. It can still be typed over.
  void _fillProducts(int index, String changedKey) {
    final row = _rows[index];
    for (final c in widget.childFields) {
      final parts = c.fieldConfig?['product_of'];
      if (parts is! List || !parts.contains(changedKey)) continue;
      if (!_isChildVisibleInRow(c, row)) continue;
      var product = 1.0;
      var ok = parts.isNotEmpty;
      for (final p in parts) {
        final v = row[p.toString()]?.toString() ?? '';
        if (!_plainAmount.hasMatch(v)) {
          ok = false;
          break;
        }
        product *= _amount(v);
      }
      if (!ok) continue;
      final text = product == product.roundToDouble()
          ? _rupees(product)
          : '₹${_inr.format(product)}';
      row[c.fieldKey] = text;
      final ctrl = _rowControllers['${index}_${c.fieldKey}'];
      if (ctrl != null && ctrl.text != text) ctrl.text = text;
    }
  }

  void _setCell(int index, DynamicFieldDef c, dynamic v) {
    _updateRowField(index, c.fieldKey, v);
    if (mounted) setState(() {});
  }

  /// [framed]: the cell sits in its own bordered box (the item cards), so
  /// it draws no focus outline of its own
  Widget _byTypeCell(int index, Map<String, dynamic> row, DynamicFieldDef c,
      {bool framed = false, String keyPrefix = 'by_type_cell', String? hint}) {
    final val = row[c.fieldKey];
    final cellKey = ValueKey('${keyPrefix}_${index}_${c.fieldKey}');
    final textStyle = GoogleFonts.poppins(
      fontSize: 13,
      color: AppColors.lightText,
      fontWeight: _isSum(c) ? FontWeight.w600 : FontWeight.w400,
    );

    switch (c.fieldType) {
      case 'checkbox':
        // The column header is the label, so the cell is the box alone
        return Align(
          alignment: framed ? Alignment.centerLeft : Alignment.center,
          child: Checkbox(
            key: cellKey,
            value: _isTicked(val),
            activeColor: framed ? _ink : AppColors.navyMid,
            visualDensity: VisualDensity.compact,
            onChanged:
                widget.readOnly ? null : (v) => _setCell(index, c, v ?? false),
          ),
        );

      case 'dropdown':
        final opts = [..._optionsOf(c)];
        final current = val?.toString() ?? '';
        if (current.isNotEmpty && !opts.contains(current)) opts.add(current);
        Widget item(String o) {
          final dot = _metalDots[o.toLowerCase()];
          return Row(
            children: [
              if (dot != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(o,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textStyle),
              ),
            ],
          );
        }
        return Padding(
          padding: const EdgeInsets.only(left: 8, right: 4),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              key: cellKey,
              value: current.isEmpty ? null : current,
              isExpanded: true,
              hint: Text(hint ?? 'Select',
                  style: GoogleFonts.poppins(fontSize: 13, color: _muted)),
              icon: const Icon(Icons.keyboard_arrow_down_rounded,
                  size: 18, color: AppColors.navyMid),
              items: [
                for (final o in opts)
                  DropdownMenuItem(value: o, child: item(o)),
              ],
              selectedItemBuilder: (_) => [for (final o in opts) item(o)],
              onChanged: widget.readOnly ? null : (v) => _setCell(index, c, v),
            ),
          ),
        );

      case 'date':
        final text = val?.toString() ?? '';
        return InkWell(
          key: cellKey,
          onTap: widget.readOnly
              ? null
              : () async {
                  DateTime? initial;
                  try {
                    initial = DateFormat('dd/MM/yyyy').parseStrict(text);
                  } catch (_) {}
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: initial ?? DateTime.now(),
                    firstDate: DateTime(1950),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (picked != null) {
                    _setCell(index, c, DateFormat('dd/MM/yyyy').format(picked));
                  }
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(text.isEmpty ? (hint ?? 'dd/mm/yyyy') : text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.isEmpty
                          ? GoogleFonts.poppins(fontSize: 13, color: _muted)
                          : textStyle),
                ),
                const Icon(Icons.calendar_today_outlined,
                    size: 15, color: AppColors.navyMid),
              ],
            ),
          ),
        );

      case 'text':
      case 'textarea':
      case 'number':
      case 'mobile':
      case 'email':
      case 'aadhaar':
      case 'pan':
      case 'year':
        final isNumber = c.fieldType == 'number' ||
            c.fieldType == 'mobile' ||
            c.fieldType == 'aadhaar' ||
            c.fieldType == 'year';
        return TextField(
          key: cellKey,
          controller: _getController(index, c.fieldKey, val),
          readOnly: widget.readOnly,
          maxLines: 1,
          keyboardType: isNumber ? TextInputType.number : TextInputType.text,
          textAlign: (_isSum(c) || c.fieldConfig?['recovery_value'] == true)
              ? TextAlign.end
              : TextAlign.start,
          textAlignVertical: TextAlignVertical.center,
          style: textStyle,
          decoration: InputDecoration(
            isDense: true,
            filled: false,
            hintText: hint ?? (framed && isNumber ? '0' : ''),
            hintStyle: GoogleFonts.poppins(fontSize: 13, color: _muted),
            contentPadding: EdgeInsets.symmetric(
                horizontal: framed ? 11 : 8, vertical: framed ? 8 : 11),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            focusedBorder: framed
                ? InputBorder.none
                : const OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide:
                        BorderSide(color: AppColors.navyAccent, width: 1.6),
                  ),
          ),
          onChanged: (v) {
            _updateRowField(index, c.fieldKey, v);
            // Only a value column changes what else is drawn (the totals)
            if ((_isSum(c) || c.fieldConfig?['recovery_value'] == true) &&
                mounted) {
              setState(() {});
            }
          },
        );

      default:
        // Other kinds (e.g. a multi-select) keep the form's own control
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: DynamicControlFactory(
            key: cellKey,
            fieldDef: c,
            controller: _getController(index, c.fieldKey, val),
            value: val,
            readOnly: widget.readOnly,
            hideLabel: true,
            formValues: _rowScoped(row),
            onChanged: (v) => _setCell(index, c, v),
          ),
        );
    }
  }
}

/// One column of the stolen / recovered property register
class _GridCol {
  final String label;
  final double min;
  final bool grow;
  final bool locked;
  final TextAlign align;
  final Widget Function(int index, Map<String, dynamic> row) cell;

  const _GridCol({
    required this.label,
    required this.min,
    required this.cell,
    this.grow = true,
    this.locked = false,
    this.align = TextAlign.start,
  });
}

/// A box in an item's line that drops a small panel down under itself
/// (Recovered / Returned). The panel floats over the form; a tap on the box,
/// on the panel's × or anywhere outside closes it. A dialog opened from the
/// panel (the date picker) does not close it.
class _DropBox extends StatefulWidget {
  const _DropBox({
    super.key,
    required this.box,
    required this.panel,
    this.onClosed,
    this.panelWidth = 270,
    this.matchBoxWidth = false,
    this.alignLeft = false,
  });

  /// The panel starts at the box's left edge (default: right edges lined up)
  final bool alignLeft;

  final double panelWidth;

  /// The panel as wide as its box, edges lined up (a simple list)
  final bool matchBoxWidth;
  final Widget Function(bool open, VoidCallback toggle) box;
  final Widget Function(VoidCallback close) panel;
  final VoidCallback? onClosed;

  @override
  State<_DropBox> createState() => _DropBoxState();
}

class _DropBoxState extends State<_DropBox> {
  final _portal = OverlayPortalController();

  void _toggle() {
    if (_portal.isShowing) {
      _close();
    } else {
      setState(_portal.show);
    }
  }

  void _close() {
    if (!_portal.isShowing || !mounted) return;
    setState(_portal.hide);
    widget.onClosed?.call();
  }

  /// Outside the box and its panel: closes it, unless a dialog (the date
  /// picker) is open above the form
  void _outside(PointerDownEvent _) {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    _close();
  }

  @override
  Widget build(BuildContext context) => OverlayPortal.overlayChildLayoutBuilder(
        controller: _portal,
        // Under the box, its right edge on the box's right edge; above the
        // box when there is no room below; always on screen
        overlayChildBuilder: (context, info) {
          final box = MatrixUtils.transformRect(
              info.childPaintTransform, Offset.zero & info.childSize);
          return CustomSingleChildLayout(
            delegate: _DropPanelLayout(
              box: box,
              width: widget.matchBoxWidth ? box.width : widget.panelWidth,
              alignLeft: widget.alignLeft,
            ),
            child: TapRegion(
              groupId: this,
              onTapOutside: _outside,
              child: Material(
                type: MaterialType.transparency,
                child: widget.panel(_close),
              ),
            ),
          );
        },
        child: TapRegion(
          groupId: this,
          onTapOutside: _portal.isShowing ? _outside : null,
          child: widget.box(_portal.isShowing, _toggle),
        ),
      );
}

/// Places a dropdown panel under its box (right edges lined up), or above
/// it when the screen has no room below
class _DropPanelLayout extends SingleChildLayoutDelegate {
  const _DropPanelLayout(
      {required this.box, required this.width, this.alignLeft = false});

  final Rect box;
  final double width;
  final bool alignLeft;
  static const double _gap = 6, _margin = 8;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
          minWidth: width,
          maxWidth: width,
          maxHeight: constraints.maxHeight - 2 * _margin);

  @override
  Offset getPositionForChild(Size size, Size child) {
    final maxLeft = size.width - child.width - _margin;
    final left = (alignLeft ? box.left : box.right - child.width)
        .clamp(_margin, maxLeft < _margin ? _margin : maxLeft);
    final below = box.bottom + _gap;
    final above = box.top - _gap - child.height;
    final fitsBelow = below + child.height <= size.height - _margin;
    final top = fitsBelow || above < _margin
        ? below.clamp(_margin, size.height - child.height - _margin)
        : above;
    return Offset(left, top.toDouble());
  }

  @override
  bool shouldRelayout(_DropPanelLayout old) =>
      old.box != box || old.width != width || old.alignLeft != alignLeft;
}
