import 'dart:math' as math;
// lib/widgets/dynamic_form/dynamic_section_builder.dart
// Groups database-driven fields into collapsible, highly legible police case sections.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import 'dynamic_control_factory.dart';
import 'dynamic_field_model.dart';

class DynamicSectionCard extends StatefulWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final List<DynamicFieldDef> fields;
  final Map<String, TextEditingController> controllers;
  final Map<String, dynamic> values;
  final Function(String key, dynamic value) onValueChanged;
  final bool readOnly;
  final bool initiallyExpanded;

  /// Fields per line when the card spans a wide row (2 otherwise)
  final int columns;
  final bool? isExpanded;
  final VoidCallback? onToggle;
  final List<String>? accusedOptions;
  final Widget? headerAction;

  /// Badge text: a number (3) or a sub-step label ("1.2").
  final Object? sectionIndex;
  final bool hideEmptyFields;
  final List<String>? designationOptions;
  final List<String>? preventiveOptions;
  final String? stationId;
  final List<dynamic>? copyOnTickRules;
  final List<DynamicFieldDef>? allFormFields;

  /// Optional per-field character limits (field_key -> max length).
  final Map<String, int>? fieldMaxLengths;

  /// The card holds several sections: show each section's name as a heading
  /// above its fields (see field_config 'card'). Default false.
  final bool showSectionHeadings;

  /// With [showSectionHeadings]: sections that start a new line of fields
  /// but show no heading of their own. Default none.
  final Set<String> hiddenSectionHeadings;

  /// No border or margin of its own (placed inside a panel).
  final bool flat;

  /// Show the collapse / expand arrow in the header.
  final bool showToggle;

  /// Smaller boxes, as in the compact person cards (A.D.). Default false.
  final bool dense;

  /// With three or more [columns]: every field keeps one column's width
  /// (a text box two), and a short line leaves the rest of the line empty
  /// instead of stretching its fields across it (N.C.). Default false.
  final bool keepColumnWidth;

  const DynamicSectionCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
    required this.fields,
    required this.controllers,
    required this.values,
    required this.onValueChanged,
    this.readOnly = false,
    this.initiallyExpanded = true,
    this.columns = 2,
    this.isExpanded,
    this.onToggle,
    this.accusedOptions,
    this.headerAction,
    this.sectionIndex,
    this.hideEmptyFields = false,
    this.designationOptions,
    this.preventiveOptions,
    this.stationId,
    this.copyOnTickRules,
    this.allFormFields,
    this.fieldMaxLengths,
    this.showSectionHeadings = false,
    this.hiddenSectionHeadings = const {},
    this.flat = false,
    this.showToggle = true,
    this.dense = false,
    this.keepColumnWidth = false,
  });

  @override
  State<DynamicSectionCard> createState() => _DynamicSectionCardState();
}

class _DynamicSectionCardState extends State<DynamicSectionCard> {
  /// Court Filing and Final Summary numbers: a case gets only one of them.
  static const _oneNumberKeys = {
    'charge_sheet_no',
    'a_final_number',
    'b_final_number',
    'c_final_number',
    'nc_final_number',
    'abeted_summary_no',
  };

  bool _expanded = false;

  bool get _isExpanded => widget.isExpanded ?? _expanded;

  void _handleToggle() {
    if (widget.onToggle != null) {
      widget.onToggle!();
    } else {
      setState(() => _expanded = !_expanded);
    }
  }

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  void didUpdateWidget(covariant DynamicSectionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isExpanded != null && widget.isExpanded != _expanded) {
      _expanded = widget.isExpanded!;
    }
  }

  // Data-driven field dependency graph: child_field_key -> parent_field_key
  static const Map<String, String> _fieldParentDependency = {
    // Remand & Custody section dependencies
    'pr_bond': 'mcr',
    'bail': 'mcr',
    'jail': 'mcr',
    'pr_bond_date': 'pr_bond',
    'surety_name': 'bail',
    'surety_age': 'bail',
    'surety_gender': 'bail',
    'surety_occupation': 'bail',
    'surety_mobile': 'bail',
    'surety_aadhaar': 'bail',
    'surety_pan': 'bail',
    'surety_address': 'bail',
    'surety_relation': 'bail',
    'jail_date': 'jail',
    // Arrest & Release conditional reveals
    'release_on_notice_datetime': 'release_on_notice',
    'anticipatory_bail_datetime': 'anticipatory_bail',
    'death_of_accused_datetime': 'death_of_accused',
    // Preventive action conditional reveals
    'bond_cancellation_date': 'bond_date',
    // Discharge section conditional reveals
    'discharge_date': 'is_discharged',
  };

  /// Shown only when both rules allow it: the field's own dependency from the
  /// database (depends_on_field_key / depends_on_value, cascading) and the
  /// parent-field graph above.
  bool _isFieldVisible(DynamicFieldDef f, [Set<String>? visiting]) {
    return _isDependencyMet(f, visiting) && _isGraphVisible(f);
  }

  bool _isDependencyMet(DynamicFieldDef f, [Set<String>? visiting]) {
    if (f.dependsOnFieldKey == null || f.dependsOnFieldKey!.trim().isEmpty) {
      return true;
    }

    final parentKey = f.dependsOnFieldKey!.trim();
    final visitSet = visiting ?? <String>{};
    if (visitSet.contains(f.fieldKey)) {
      return false; // Break cyclic dependencies safely
    }
    visitSet.add(f.fieldKey);

    // If parent field exists in this field list, evaluate parent's visibility first (cascading)
    final parentField =
        widget.fields.where((item) => item.fieldKey == parentKey).firstOrNull;
    if (parentField != null) {
      final isParentVis = _isFieldVisible(parentField, visitSet);
      if (!isParentVis) return false;
    }

    final rawVal =
        widget.values[parentKey] ?? widget.controllers[parentKey]?.text;
    if (rawVal == null) return false;

    return dependsOnValueMatches(rawVal, f.dependsOnValue,
        parentIsMultiSelect: parentField?.fieldType == 'multi_select');
  }

  void _pruneHiddenFields() {
    bool changed = true;
    int maxPasses = 10;
    while (changed && maxPasses > 0) {
      changed = false;
      maxPasses--;
      for (final f in widget.fields) {
        if (!_isFieldVisible(f)) {
          if (widget.values.containsKey(f.fieldKey)) {
            widget.values.remove(f.fieldKey);
            widget.onValueChanged(f.fieldKey, null);
            changed = true;
          }
          if (widget.controllers.containsKey(f.fieldKey)) {
            if (widget.controllers[f.fieldKey]!.text.isNotEmpty) {
              widget.controllers[f.fieldKey]!.clear();
              changed = true;
            }
          }
          final dateKey = '${f.fieldKey}_date';
          if (widget.values.containsKey(dateKey)) {
            widget.values.remove(dateKey);
            widget.onValueChanged(dateKey, null);
            changed = true;
          }
          if (widget.controllers.containsKey(dateKey)) {
            if (widget.controllers[dateKey]!.text.isNotEmpty) {
              widget.controllers[dateKey]!.clear();
              changed = true;
            }
          }
        }
      }
    }
  }

  bool _isCopyTrigger(String fieldKey) {
    return (widget.copyOnTickRules ?? const []).any((rule) =>
        rule is Map &&
        (rule['trigger_field'] ?? rule['tick_field'])?.toString() == fieldKey);
  }

  void _handleCopyOnTick(String triggerKey) {
    if (widget.copyOnTickRules == null || widget.copyOnTickRules!.isEmpty) {
      return;
    }

    for (final rule in widget.copyOnTickRules!) {
      if (rule is! Map) continue;
      final tKey = (rule['trigger_field'] ?? rule['tick_field'])?.toString();
      if (tKey == triggerKey) {
        final sKey = (rule['source_field'] ?? rule['from_field'])?.toString();
        final tgtKey = (rule['target_field'] ?? rule['to_field'])?.toString();
        if (sKey != null &&
            tgtKey != null &&
            sKey.isNotEmpty &&
            tgtKey.isNotEmpty) {
          final sVal = widget.controllers[sKey]?.text ??
              widget.values[sKey]?.toString() ??
              '';
          widget.values[tgtKey] = sVal;
          if (widget.controllers.containsKey(tgtKey)) {
            widget.controllers[tgtKey]?.text = sVal;
          } else {
            try {
              widget.controllers
                  .putIfAbsent(tgtKey, () => TextEditingController(text: sVal));
            } catch (_) {}
          }
          widget.onValueChanged(tgtKey, sVal);
        }
      }
    }
  }

  bool _isGraphVisible(DynamicFieldDef f) {
    var currentKey = f.fieldKey;
    while (_fieldParentDependency.containsKey(currentKey)) {
      final parentKey = _fieldParentDependency[currentKey]!;
      final parentVal =
          widget.values[parentKey] ?? widget.controllers[parentKey]?.text;
      final isParentTrue = parentVal == true ||
          parentVal == 'true' ||
          parentVal == '1' ||
          (parentVal is String &&
              parentVal.trim().isNotEmpty &&
              parentVal.toLowerCase() != 'false');
      if (!isParentTrue) return false;
      currentKey = parentKey;
    }
    return true;
  }

  bool _isFieldEmpty(DynamicFieldDef f) {
    // A Recovered Property view (layout recovery_of) has no value of its
    // own: it shows its source list's rows
    final layout = f.fieldConfig?['layout']?.toString();
    if (layout == 'recovery_of' || layout == 'part_of') {
      final src = widget.values[f.fieldConfig?['source']?.toString()];
      return src is! List || src.isEmpty;
    }
    final ctrl = widget.controllers[f.fieldKey];
    if (ctrl != null && ctrl.text.trim().isNotEmpty) {
      if (ctrl.text.trim().toLowerCase() == 'false') return true;
      return false;
    }
    final val = widget.values[f.fieldKey];
    if (val != null) {
      if (val is bool) return !val;
      if (val.toString().trim().isNotEmpty &&
          val.toString().trim().toLowerCase() != 'false') {
        return false;
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final baseFields = widget.fields
        .where((f) => f.parentFieldKey == null || f.parentFieldKey!.isEmpty)
        .where(_isFieldVisible)
        .toList();
    if (baseFields.isEmpty) return const SizedBox.shrink();

    final visibleFields = (widget.readOnly && widget.hideEmptyFields)
        ? baseFields.where((f) => !_isFieldEmpty(f)).toList()
        : baseFields;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 600;
    // PC layout only: phones and tablets keep their current look
    final isDesktop = screenWidth >= 1000;

    // "x of y filled" counts the fields a user types or picks a value in
    final countable = visibleFields
        .where((f) => f.fieldType != 'file' && f.fieldType != 'repeating_group')
        .toList();
    final filledCount = countable.where((f) => !_isFieldEmpty(f)).length;

    return Container(
      margin: widget.flat
          ? EdgeInsets.zero
          : EdgeInsets.only(bottom: isCompact ? 5.0 : 6.0),
      decoration: widget.flat
          ? const BoxDecoration(color: Colors.white)
          : BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(
                  isCompact ? AppRadius.md : AppRadius.lg),
              boxShadow: const [],
              border: Border.all(color: AppColors.lightBorder),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Bar (none inside a panel: the tab names the section)
          if (!widget.flat)
            InkWell(
              onTap: _handleToggle,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(isCompact ? AppRadius.md : AppRadius.lg),
                bottom: Radius.circular(_isExpanded
                    ? 0
                    : (isCompact ? AppRadius.md : AppRadius.lg)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 12 : 16,
                  vertical: isCompact ? 8 : 10,
                ),
                child: Row(
                  children: [
                    Container(
                      // Grows for a longer label like "2.10"
                      constraints: BoxConstraints(
                        minWidth: isCompact ? 28 : 32,
                        minHeight: isCompact ? 28 : 32,
                        maxHeight: isCompact ? 28 : 32,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        // PC: solid navy number badge; phone keeps the tint
                        color: isDesktop
                            ? AppColors.navyMid
                            : AppColors.navyMid.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(isDesktop ? 6 : 8),
                      ),
                      alignment: Alignment.center,
                      child: widget.sectionIndex != null
                          ? Text(
                              '${widget.sectionIndex}',
                              style: GoogleFonts.poppins(
                                fontSize: isCompact ? 12.0 : 13.5,
                                fontWeight: FontWeight.w700,
                                color: isDesktop
                                    ? Colors.white
                                    : AppColors.navyDark,
                              ),
                            )
                          : Icon(widget.icon,
                              size: isCompact ? 16 : 18,
                              color:
                                  isDesktop ? Colors.white : AppColors.navyMid),
                    ),
                    SizedBox(width: isCompact ? 10 : 12),
                    Expanded(
                      child: Text(
                        widget.title,
                        style: GoogleFonts.poppins(
                          fontSize: isCompact ? 13.5 : 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navyDark,
                        ),
                      ),
                    ),
                    if (widget.headerAction != null) ...[
                      widget.headerAction!,
                      const SizedBox(width: 8),
                    ],
                    if (isDesktop && !widget.readOnly && countable.isNotEmpty)
                      Text(
                        '$filledCount of ${countable.length} filled',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: filledCount == countable.length
                              ? const Color(0xFF2E7D32)
                              : AppColors.lightSubText,
                        ),
                      )
                    else if (visibleFields.length > 1)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: AppColors.navyMid.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${visibleFields.length} fields',
                          style: GoogleFonts.poppins(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navyMid,
                          ),
                        ),
                      ),
                    if (widget.showToggle) const SizedBox(width: 4),
                    if (widget.showToggle)
                      Tooltip(
                        message: _isExpanded ? 'Collapse' : 'Expand',
                        child: Padding(
                          padding: const EdgeInsets.all(4.0),
                          child: AnimatedRotation(
                            turns: _isExpanded ? 0.5 : 0.0,
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeInOutCubic,
                            child: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: AppColors.navyMid,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

          // Fields Grid / Column with smooth AnimatedCrossFade
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity, height: 0),
            secondChild: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.flat)
                  const Divider(height: 1, color: AppColors.lightBorder),
                if (visibleFields.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(isCompact ? 10.0 : 12.0),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: AppColors.lightBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline_rounded,
                              size: 18, color: AppColors.navyMid),
                          const SizedBox(width: 10),
                          Text(
                            'No data recorded for this section',
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              color: AppColors.lightSubText,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 12.0 : 16.0,
                      vertical: isCompact ? 10.0 : 12.0,
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        // Two fields per line on tablet/desktop once wide enough;
                        // phones keep a full-width single column for scanning.
                        final isWide = !isCompact && constraints.maxWidth > 340;
                        // Date (and short text, e.g. a Reason) fields that
                        // open when a checkbox is ticked (depends_on_field_key
                        // = the checkbox) are drawn inside the checkbox's
                        // card, side by side, not as separate cells
                        const dateTypes = {'date', 'datetime', 'time'};
                        bool nestable(DynamicFieldDef f) =>
                            dateTypes.contains(f.fieldType) ||
                            (f.fieldType == 'text' &&
                                f.fieldKey.endsWith('_reason'));
                        final checkboxKeys = {
                          for (final f in visibleFields)
                            if (f.fieldType == 'checkbox') f.fieldKey
                        };
                        final nestedDates = <String, List<DynamicFieldDef>>{};
                        for (final f in visibleFields) {
                          final parent = f.dependsOnFieldKey?.trim() ?? '';
                          if (nestable(f) && checkboxKeys.contains(parent)) {
                            nestedDates.putIfAbsent(parent, () => []).add(f);
                          }
                        }
                        final nestedKeys = {
                          for (final l in nestedDates.values)
                            for (final f in l) f.fieldKey,
                          // Drawn inside their tick (field_config 'with_date')
                          for (final f in visibleFields)
                            if (f.fieldConfig?['with_date'] == true)
                              '${f.fieldKey}_date',
                          // Drawn on the line of their first step
                          for (final f in visibleFields)
                            if (f.fieldConfig?['step'] != null &&
                                f.fieldConfig?['step'] != 1)
                              f.fieldKey,
                        };
                        // Court Filing numbers: only one of them can be
                        // entered; once one is filled the empty others lock
                        // (a case saved earlier with several keeps them
                        // editable so they can be cleared)
                        String? groupLockHint(DynamicFieldDef f) {
                          if (!_oneNumberKeys.contains(f.fieldKey)) return null;
                          String text(String k) =>
                              (widget.values[k] ?? '').toString().trim();
                          if (text(f.fieldKey).isNotEmpty) return null;
                          for (final other in visibleFields) {
                            if (other.fieldKey != f.fieldKey &&
                                _oneNumberKeys.contains(other.fieldKey) &&
                                text(other.fieldKey).isNotEmpty) {
                              return 'Clear ${other.fieldLabel} to use this';
                            }
                          }
                          return null;
                        }

                        Widget buildControl(DynamicFieldDef f,
                            {bool oneLine = false,
                            bool hideLabel = false,
                            bool stepLocked = false,
                            bool stepLine = false,
                            double? checkboxBoxHeight}) {
                          // A panchanama tick keeps its date & time in
                          // '<key>_date'; when its own date & time is a field
                          // (one datetime field opened by the tick, e.g.
                          // Attempt to Murder Inquest Panchanama), the tick's
                          // date button reads and fills that field instead,
                          // inside the tick
                          // (all fields, so it is known before the tick
                          // opens it)
                          final own = [
                            for (final x in widget.fields)
                              if (x.dependsOnFieldKey?.trim() == f.fieldKey &&
                                  x.fieldType == 'datetime')
                                x
                          ];
                          String lower(String? x) => (x ?? '').toLowerCase();
                          final isPanchTick = f.fieldType == 'checkbox' &&
                              (lower(f.fieldKey).contains('panch') ||
                                  lower(f.fieldLabel).contains('panchanama') ||
                                  lower(f.section).contains('panchanama') ||
                                  lower(f.section).contains('panchnama'));
                          final dateKey = isPanchTick &&
                                  own.length == 1 &&
                                  own.first.fieldType == 'datetime'
                              ? own.first.fieldKey
                              : '${f.fieldKey}_date';
                          TextEditingController? dateCtrl =
                              widget.controllers[dateKey];
                          if (dateCtrl == null) {
                            try {
                              dateCtrl = widget.controllers.putIfAbsent(
                                dateKey,
                                () => TextEditingController(
                                  text:
                                      widget.values[dateKey]?.toString() ?? '',
                                ),
                              );
                            } catch (_) {
                              dateCtrl = TextEditingController(
                                text: widget.values[dateKey]?.toString() ?? '',
                              );
                            }
                          }
                          if (widget.values[dateKey] != null &&
                              dateCtrl.text.isEmpty) {
                            dateCtrl.text = widget.values[dateKey].toString();
                          }

                          TextEditingController? fieldCtrl =
                              widget.controllers[f.fieldKey];
                          if (fieldCtrl == null) {
                            try {
                              fieldCtrl = widget.controllers.putIfAbsent(
                                f.fieldKey,
                                () => TextEditingController(
                                  text: widget.values[f.fieldKey]?.toString() ??
                                      '',
                                ),
                              );
                            } catch (_) {
                              fieldCtrl = TextEditingController(
                                text:
                                    widget.values[f.fieldKey]?.toString() ?? '',
                              );
                            }
                          }
                          if (widget.values[f.fieldKey] != null &&
                              fieldCtrl.text.isEmpty) {
                            fieldCtrl.text =
                                widget.values[f.fieldKey].toString();
                          }
                          if ((widget.values[f.fieldKey] == null ||
                                  widget.values[f.fieldKey]
                                      .toString()
                                      .isEmpty) &&
                              f.defaultValue != null &&
                              f.defaultValue!.isNotEmpty) {
                            widget.values[f.fieldKey] = f.defaultValue;
                            fieldCtrl.text = f.defaultValue!;
                          }

                          final inner = nestedDates[f.fieldKey];
                          return DynamicControlFactory(
                            fieldDef: f,
                            dense: widget.dense,
                            oneLineTextArea: oneLine,
                            stepLocked: stepLocked,
                            stepLine: stepLine,
                            hideLabel: hideLabel,
                            checkboxBoxHeight: checkboxBoxHeight,
                            lockedHint: groupLockHint(f),
                            checkboxChild: inner == null
                                ? null
                                : LayoutBuilder(
                                    builder: (context, box) {
                                      final controls = [
                                        for (final d in inner)
                                          buildControl(d, hideLabel: true),
                                      ];
                                      if (controls.length > 1 &&
                                          box.maxWidth >= 420) {
                                        return Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            for (var i = 0;
                                                i < controls.length;
                                                i++) ...[
                                              if (i > 0)
                                                const SizedBox(width: 10),
                                              Expanded(child: controls[i]),
                                            ],
                                          ],
                                        );
                                      }
                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (var i = 0;
                                              i < controls.length;
                                              i++) ...[
                                            if (i > 0)
                                              const SizedBox(height: 8),
                                            controls[i],
                                          ],
                                        ],
                                      );
                                    },
                                  ),
                            controller: fieldCtrl,
                            value: widget.values[f.fieldKey],
                            onChanged: (val) {
                              final oldVal = widget.values[f.fieldKey];
                              widget.values[f.fieldKey] = val;
                              widget.onValueChanged(f.fieldKey, val);

                              final wasTicked = (oldVal == true ||
                                  oldVal == 'true' ||
                                  oldVal == 1 ||
                                  oldVal == '1' ||
                                  oldVal == 'Yes');
                              final isTicked = (val == true ||
                                  val == 'true' ||
                                  val == 1 ||
                                  val == '1' ||
                                  val == 'Yes');
                              if (!wasTicked && isTicked) {
                                _handleCopyOnTick(f.fieldKey);
                              }

                              _pruneHiddenFields();
                              if (mounted) setState(() {});
                            },
                            readOnly: widget.readOnly ||
                                f.isReadOnly ||
                                f.isAutoGenerated,
                            accusedOptions: widget.accusedOptions,
                            designationOptions: widget.designationOptions,
                            preventiveOptions: widget.preventiveOptions,
                            dateController: dateCtrl,
                            stationId: widget.stationId,
                            allFields: widget.allFormFields ?? widget.fields,
                            formValues: widget.values,
                            maxLength: widget.fieldMaxLengths?[f.fieldKey],
                            compact: f.fieldType == 'checkbox' &&
                                _isCopyTrigger(f.fieldKey),
                            onMultiFieldChanged: (extraVals) {
                              for (final e in extraVals.entries) {
                                widget.values[e.key] = e.value;
                                widget.controllers[e.key]?.text =
                                    e.value?.toString() ?? '';
                                widget.onValueChanged(e.key, e.value);
                              }
                              _pruneHiddenFields();
                              if (mounted) setState(() {});
                            },
                            onDateChanged: (val) {
                              widget.values[dateKey] = val;
                              widget.onValueChanged(dateKey, val);
                              _pruneHiddenFields();
                              if (mounted) setState(() {});
                            },
                          );
                        }

                        final rowSpacing = isCompact ? 8.0 : 10.0;

                        // A line of steps (field_config 'step'): the first
                        // one, then the fields that open on its Yes, greyed
                        // out until then
                        Widget stepsLine(DynamicFieldDef first) {
                          final open =
                              widget.values[first.fieldKey]?.toString() ==
                                  'Yes';
                          final next = [
                            for (final x in widget.fields)
                              if (x.fieldConfig?['step'] != null &&
                                  x.dependsOnFieldKey?.trim() == first.fieldKey)
                                x
                          ]..sort((a, b) => (a.fieldConfig!['step'] as int)
                              .compareTo(b.fieldConfig!['step'] as int));
                          final row = constraints.maxWidth >= 560;
                          final steps = [
                            buildControl(first,
                                stepLine: row && next.isNotEmpty),
                            for (final x in next)
                              buildControl(x,
                                  stepLocked: !open,
                                  stepLine: row && x != next.last),
                          ];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                first.fieldConfig?['step_title']?.toString() ??
                                    first.fieldLabel,
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.navyDark,
                                ),
                              ),
                              const SizedBox(height: 3),
                              if (row)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (var i = 0; i < steps.length; i++) ...[
                                      if (i > 0) const SizedBox(width: 18),
                                      Expanded(child: steps[i]),
                                    ],
                                  ],
                                )
                              else
                                for (var i = 0; i < steps.length; i++)
                                  Padding(
                                    padding: EdgeInsets.only(
                                        top: i > 0 ? rowSpacing : 0),
                                    child: steps[i],
                                  ),
                              // Close together: the card fits one screen
                              const SizedBox(height: 6),
                              const Divider(
                                  height: 1, color: AppColors.lightBorder),
                            ],
                          );
                        }

                        Widget layoutFields(List<DynamicFieldDef> all) {
                          final fields = all
                              .where((f) => !nestedKeys.contains(f.fieldKey))
                              .toList();
                          if (!isWide) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: fields.map((f) {
                                return Padding(
                                  padding: EdgeInsets.only(bottom: rowSpacing),
                                  child: f.fieldConfig?['step'] == 1
                                      ? stepsLine(f)
                                      : buildControl(f),
                                );
                              }).toList(),
                            );
                          }

                          // Special one-line layout for CCTV & CDR (3 compact fields)
                          if (widget.title.toLowerCase().contains('cctv') &&
                              fields.length == 3) {
                            return Padding(
                              padding: EdgeInsets.only(bottom: rowSpacing),
                              child: Row(
                                // Bottom-aligned: the checkbox card has no
                                // label above it, the two dates do, so the
                                // card lines up with the date boxes
                                crossAxisAlignment: CrossAxisAlignment.end,
                                // In display order; the checkbox box is
                                // narrower and as tall as the date boxes
                                children: [
                                  for (var i = 0; i < 3; i++) ...[
                                    if (i > 0) const SizedBox(width: 16),
                                    Expanded(
                                      flex: fields[i].fieldType == 'checkbox'
                                          ? 3
                                          : 4,
                                      child: buildControl(fields[i],
                                          checkboxBoxHeight: 44),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }

                          // 2-Column Responsive Grid on wider screens: single-line
                          // fields in pairs, in display order; textareas, repeating
                          // groups, Act / Section pickers and radio groups with
                          // more than two choices take a full row, so their
                          // options sit side by side instead of wrapping
                          bool hasManyChoices(DynamicFieldDef f) {
                            if (f.options.isNotEmpty) {
                              return f.options.length > 2;
                            }
                            // Choices come from the server, count unknown; a
                            // Yes / No list is two.
                            final src = (f.optionsSource ?? '').toLowerCase();
                            return src.isNotEmpty && !src.contains('yes_no');
                          }

                          // A Yes / No radio, drawn as one checkbox tile
                          bool isYesNo(DynamicFieldDef f) {
                            if (f.fieldType != 'radio') return false;
                            // (a 'check_text' tick is an ordinary field; a
                            // tick with its date has its own line below)
                            if (f.fieldConfig?['check_text'] != null ||
                                f.fieldConfig?['with_date'] == true) {
                              return false;
                            }
                            if (f.options.isEmpty) {
                              return RegExp(r'(^|/)options/yes_no/?$').hasMatch(
                                  (f.optionsSource ?? '').trim().toLowerCase());
                            }
                            final o = f.options
                                .map((x) => x.trim().toLowerCase())
                                .toSet();
                            return o.length == 2 &&
                                o.containsAll(const ['yes', 'no']);
                          }

                          bool isFullWidth(DynamicFieldDef f) =>
                              f.fieldType == 'textarea' ||
                              f.fieldType == 'repeating_group' ||
                              f.fieldType == 'repeater' ||
                              f.fieldType == 'charges' ||
                              (f.fieldType == 'radio' && hasManyChoices(f));
                          final items = <Widget>[];
                          final pending = <DynamicFieldDef>[];
                          // Slots each pending field takes on its line
                          final pendingW = <int>[];
                          int used() => pendingW.fold(0, (a, b) => a + b);

                          // Fields per line: the card's columns on a wide
                          // card, otherwise two
                          // (five per line: short fields, so narrower)
                          final minW = widget.columns == 5 ? 150 : 190;
                          final cap =
                              math.max(2, constraints.maxWidth ~/ minW).toInt();
                          final perLine = widget.columns > 2
                              ? widget.columns.clamp(2, cap).clamp(2, 6)
                              : 2;
                          // With three or more per line a text box (e.g.
                          // Address) takes two slots instead of a full row
                          bool wideBox(DynamicFieldDef f) =>
                              perLine >= 3 && f.fieldType == 'textarea';
                          // Yes / No tiles per line
                          final tilesPerLine = constraints.maxWidth >= 640
                              ? 3
                              : constraints.maxWidth >= 360
                                  ? 2
                                  : 1;
                          // Three per line, text box + one field + a run
                          // of Yes / No tiles that would leave one tile
                          // alone (Exact Place | Type of Location, then
                          // 3 + 1 tiles): the text box takes one slot and
                          // the first tile joins its line, three to a row
                          bool narrowBoxBeforeTiles(int fi) {
                            if (perLine < 3 || tilesPerLine != 3) {
                              return false;
                            }
                            if (fields[fi].fieldType != 'textarea' ||
                                fi + 2 >= fields.length) {
                              return false;
                            }
                            final mid = fields[fi + 1];
                            if (isFullWidth(mid) || isYesNo(mid)) return false;
                            var n = 0;
                            for (var j = fi + 2;
                                j < fields.length && isYesNo(fields[j]);
                                j++) {
                              n++;
                            }
                            return n > 0 && n % 3 == 1;
                          }

                          Widget lineItem(
                              DynamicFieldDef f, List<DynamicFieldDef> line) {
                            final oneLine =
                                f.fieldType == 'textarea' && line.length > 1;
                            final control = buildControl(f, oneLine: oneLine);
                            // level a checkbox with the boxes beside it,
                            // below their labels
                            // (a 'check_text' tick has its own label above)
                            final tile = (f.fieldType == 'checkbox' &&
                                    f.fieldConfig?['check_text'] == null) ||
                                isYesNo(f);
                            if (isDesktop &&
                                tile &&
                                line.any((x) =>
                                    x.fieldType != 'checkbox' && !isYesNo(x))) {
                              return Padding(
                                padding: const EdgeInsets.only(top: 22),
                                child: control,
                              );
                            }
                            return control;
                          }

                          // Field count of the last short line that shared
                          // its width out equally (null if the last line
                          // kept the grid)
                          int? prevSharedCount;
                          // The last line filled the grid
                          var prevFull = false;

                          // Five per line: a wide box also covers the gaps
                          // between its columns, so the fields of both lines
                          // sit exactly under each other
                          int spanFlex(int w) {
                            if (perLine != 5) return w;
                            final col = (constraints.maxWidth - 4 * 18) / 5;
                            return ((col * w + 18 * (w - 1)) * 10).round();
                          }

                          void flushPair() {
                            if (pending.isEmpty) return;
                            final line = [...pending];
                            var widths = [...pendingW];
                            final full = used() == perLine;
                            // keepColumnWidth (N.C.): each field one column
                            // wide, the rest of a short line left empty
                            if (widget.keepColumnWidth && perLine >= 3) {
                              final rest = perLine - used();
                              pending.clear();
                              pendingW.clear();
                              prevSharedCount = null;
                              prevFull = true;
                              items.add(
                                Padding(
                                  padding: EdgeInsets.only(bottom: rowSpacing),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      for (var i = 0; i < line.length; i++) ...[
                                        if (i > 0) const SizedBox(width: 18),
                                        Expanded(
                                          flex: widths[i],
                                          child: lineItem(line[i], line),
                                        ),
                                      ],
                                      for (var i = 0; i < rest; i++) ...[
                                        const SizedBox(width: 18),
                                        const Expanded(
                                            child: SizedBox.shrink()),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                              return;
                            }
                            // Same number of fields as a short line just
                            // above it: split equally so the columns line up
                            // (e.g. Address | Occurrence under Village |
                            // Area, not 2:1 against 1:1)
                            if (prevSharedCount == line.length) {
                              widths = List.filled(line.length, 1);
                            }
                            // Short line under a full grid line: keep the
                            // grid so each field sits under a column (e.g.
                            // Occupation under Aadhaar); a text box at the
                            // end (Address) stretches over the spare slots
                            final keepGrid = !full &&
                                perLine >= 3 &&
                                prevFull &&
                                prevSharedCount != line.length;
                            var spare = 0;
                            if (keepGrid) {
                              final rest = perLine - used();
                              if (line.last.fieldType == 'textarea') {
                                widths.last += rest;
                              } else {
                                spare = rest;
                              }
                            }
                            prevSharedCount = !full && perLine >= 3 && !keepGrid
                                ? line.length
                                : null;
                            prevFull = full || keepGrid;
                            pending.clear();
                            pendingW.clear();
                            // PC: a field left alone on its line takes the
                            // full width instead of leaving half empty
                            if (isDesktop &&
                                line.length == 1 &&
                                line.first.fieldType != 'checkbox') {
                              items.add(
                                Padding(
                                  padding: EdgeInsets.only(bottom: rowSpacing),
                                  child: buildControl(line.first),
                                ),
                              );
                              return;
                            }
                            // A full line keeps the grid; a short line with
                            // three or more per line shares its width out
                            // (no empty slots), with two per line it keeps
                            // its empty half so columns stay aligned
                            final slots = full || perLine >= 3
                                ? line.length + spare
                                : perLine;
                            items.add(
                              Padding(
                                padding: EdgeInsets.only(bottom: rowSpacing),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (var i = 0; i < slots; i++) ...[
                                      if (i > 0) const SizedBox(width: 18),
                                      Expanded(
                                        flex: spanFlex(
                                            i < widths.length ? widths[i] : 1),
                                        child: i >= line.length
                                            ? const SizedBox.shrink()
                                            : lineItem(line[i], line),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          }

                          for (var fi = 0; fi < fields.length; fi++) {
                            final f = fields[fi];
                            // PC, two per line: a text box (e.g. Address)
                            // shares its line with the next field when that
                            // field would otherwise sit alone
                            final next =
                                fi + 1 < fields.length ? fields[fi + 1] : null;
                            if (isDesktop &&
                                perLine == 2 &&
                                pending.isEmpty &&
                                f.fieldType == 'textarea' &&
                                next != null &&
                                !isFullWidth(next) &&
                                next.fieldType != 'checkbox' &&
                                (fi + 2 >= fields.length ||
                                    isFullWidth(fields[fi + 2]))) {
                              items.add(
                                Padding(
                                  padding: EdgeInsets.only(bottom: rowSpacing),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                          child:
                                              buildControl(f, oneLine: true)),
                                      const SizedBox(width: 18),
                                      Expanded(child: buildControl(next)),
                                    ],
                                  ),
                                ),
                              );
                              fi++;
                              continue;
                            }
                            if (f.fieldConfig?['step'] == 1) {
                              flushPair();
                              prevSharedCount = null;
                              prevFull = false;
                              items.add(
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: stepsLine(f),
                                ),
                              );
                              continue;
                            }
                            // A run of ticks with their date inside
                            // (Post-Mortem): four to a line on a wide card
                            bool hasDate(DynamicFieldDef f) =>
                                f.fieldConfig?['with_date'] == true;
                            if (hasDate(f)) {
                              final run = <DynamicFieldDef>[f];
                              while (fi + 1 < fields.length &&
                                  hasDate(fields[fi + 1])) {
                                run.add(fields[++fi]);
                              }
                              flushPair();
                              // No empty space under the last line
                              final below =
                                  fi + 1 < fields.length ? rowSpacing : 0.0;
                              prevSharedCount = null;
                              prevFull = false;
                              final per = constraints.maxWidth >= 700 ? 4 : 2;
                              // Post-Mortem not ticked yet: say what it opens
                              if (run.length == 1 &&
                                  f.fieldKey == 'caw_postmortem' &&
                                  !widget.readOnly) {
                                items.add(
                                  Padding(
                                    padding: EdgeInsets.only(bottom: below),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: (constraints.maxWidth -
                                                  12 * (per - 1)) /
                                              per,
                                          child: buildControl(f),
                                        ),
                                        const SizedBox(width: 18),
                                        Expanded(
                                          child: Text(
                                            'Tick Post-Mortem to open the '
                                            'report and viscera boxes',
                                            style: GoogleFonts.poppins(
                                              fontSize: 12.5,
                                              color: AppColors.lightSubText,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                                continue;
                              }
                              for (var s = 0; s < run.length; s += per) {
                                items.add(
                                  Padding(
                                    padding: EdgeInsets.only(
                                        bottom: s + per < run.length
                                            ? rowSpacing
                                            : below),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (var i = 0; i < per; i++) ...[
                                          if (i > 0) const SizedBox(width: 12),
                                          Expanded(
                                            child: s + i < run.length
                                                ? buildControl(run[s + i])
                                                : const SizedBox.shrink(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              }
                              continue;
                            }
                            // A run of Yes / No checkbox tiles ("Witness
                            // Examined", "ANPR Data Checked"): three to a
                            // line on a wide card, columns kept aligned
                            if (isYesNo(f)) {
                              final run = <DynamicFieldDef>[f];
                              while (fi + 1 < fields.length &&
                                  isYesNo(fields[fi + 1])) {
                                run.add(fields[++fi]);
                              }
                              // A short line left by a narrowed text box:
                              // the first tiles fill its spare slots
                              if (perLine >= 3 &&
                                  tilesPerLine == 3 &&
                                  pending.isNotEmpty &&
                                  pending.first.fieldType == 'textarea' &&
                                  pendingW.first == 1 &&
                                  used() < 3) {
                                while (used() < 3 && run.isNotEmpty) {
                                  pending.add(run.removeAt(0));
                                  pendingW.add(1);
                                }
                              }
                              flushPair();
                              prevSharedCount = null;
                              prevFull = false;
                              final per = tilesPerLine;
                              for (var s = 0; s < run.length; s += per) {
                                items.add(
                                  Padding(
                                    padding:
                                        EdgeInsets.only(bottom: rowSpacing),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (var i = 0; i < per; i++) ...[
                                          if (i > 0) const SizedBox(width: 12),
                                          Expanded(
                                            child: s + i < run.length
                                                ? buildControl(run[s + i])
                                                : const SizedBox.shrink(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              }
                              continue;
                            }
                            if (isFullWidth(f) && !wideBox(f)) {
                              flushPair();
                              prevSharedCount = null;
                              prevFull = false;
                              items.add(
                                Padding(
                                  padding: EdgeInsets.only(bottom: rowSpacing),
                                  child: buildControl(f),
                                ),
                              );
                              continue;
                            }
                            final w =
                                wideBox(f) && !narrowBoxBeforeTiles(fi) ? 2 : 1;
                            if (used() + w > perLine) flushPair();
                            pending.add(f);
                            pendingW.add(w);
                            // field_config line_end: the line ends after this
                            // field (A.D. Year: AD No. | Year, then IO Name |
                            // IO Designation, half each)
                            if (used() >= perLine ||
                                f.fieldConfig?['line_end'] == true) {
                              flushPair();
                            }
                          }
                          flushPair();

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: items,
                          );
                        }

                        if (!widget.showSectionHeadings) {
                          return layoutFields(visibleFields);
                        }

                        // Several sections in one card: each keeps its own
                        // heading above its fields
                        final runs =
                            <MapEntry<String, List<DynamicFieldDef>>>[];
                        for (final f in visibleFields) {
                          final heading = f.section ?? '';
                          if (runs.isEmpty || runs.last.key != heading) {
                            runs.add(MapEntry(heading, []));
                          }
                          runs.last.value.add(f);
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < runs.length; i++) ...[
                              if (runs[i].key.isNotEmpty &&
                                  !widget.hiddenSectionHeadings
                                      .contains(runs[i].key))
                                Padding(
                                  padding: EdgeInsets.only(
                                    top: i == 0 ? 0 : 6,
                                    bottom: rowSpacing,
                                  ),
                                  child: _SectionHeading(runs[i].key),
                                ),
                              layoutFields(runs[i].value),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
            crossFadeState: _isExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 250),
            sizeCurve: Curves.easeInOutCubic,
          ),
        ],
      ),
    );
  }
}

/// A section's name inside a card that holds several sections.
class _SectionHeading extends StatelessWidget {
  final String text;

  const _SectionHeading(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(bottom: 6),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.lightBorder)),
      ),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.navyMid,
        ),
      ),
    );
  }
}
