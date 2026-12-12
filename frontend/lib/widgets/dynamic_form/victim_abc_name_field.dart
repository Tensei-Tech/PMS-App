// Victim name as "ABC <number>" (POCSO, Crime Against Women): the victim's
// real name is never written down. The officer types only the number.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';

/// Key, in a list row's form values, of the list's other rows (see
/// DynamicRepeatingGroupWidget), so a victim name is not used twice.
const siblingRowsKey = '__sibling_rows';

/// Options source of a victim names group (pocso_victim_names,
/// caw_victim_names): ABC 1, ABC 2, ...
bool isVictimAbcSource(String? source) => RegExp(r'(^|[/_])victim_names/?$')
    .hasMatch((source ?? '').trim().toLowerCase());

/// The other victims' names, from a list row's form values.
Set<String> takenVictimNames(Map<String, dynamic>? formValues, String key) {
  final rows = formValues?[siblingRowsKey];
  return {
    if (rows is List)
      for (final r in rows)
        if (r is Map && (r[key]?.toString().trim() ?? '').isNotEmpty)
          r[key].toString().trim(),
  };
}

/// "ABC 89" from "89", "abc89", "ABC  089"; null when there is no number.
String? abcVictimName(String? raw) {
  final m = RegExp(r'^\s*(?:abc)?\s*0*(\d{1,4})\s*$', caseSensitive: false)
      .firstMatch(raw ?? '');
  if (m == null || m.group(1)!.isEmpty) return null;
  final n = int.parse(m.group(1)!);
  return n == 0 ? null : 'ABC $n';
}

int _numberOf(String name) =>
    int.tryParse(name.replaceAll(RegExp(r'\D'), '')) ?? 0;

/// Box that opens a small panel below it: the names added in this case (to
/// pick from) and a compact "ABC [number] +" row to add one more. Saves the
/// chosen name ("ABC 89") through [controller] and [onChanged].
class VictimAbcNameField extends StatefulWidget {
  final String label;
  final bool isRequired;
  final bool readOnly;
  final String? value;
  final TextEditingController? controller;
  final ValueChanged<String?>? onChanged;
  final InputDecoration decoration;

  /// Names of the case's other victims: listed (greyed, not pickable) and
  /// never added again.
  final Set<String> takenNames;

  const VictimAbcNameField({
    super.key,
    required this.label,
    required this.decoration,
    this.isRequired = false,
    this.readOnly = false,
    this.value,
    this.controller,
    this.onChanged,
    this.takenNames = const {},
  });

  @override
  State<VictimAbcNameField> createState() => _VictimAbcNameFieldState();
}

class _VictimAbcNameFieldState extends State<VictimAbcNameField> {
  final _number = TextEditingController();
  final _numberFocus = FocusNode();
  final List<String> _names = [];
  bool _open = false;
  String? _addError;

  String? get _current {
    final v = widget.value?.toString() ?? widget.controller?.text;
    return (v == null || v.trim().isEmpty) ? null : v.trim();
  }

  @override
  void initState() {
    super.initState();
    _remember(_current);
  }

  @override
  void didUpdateWidget(covariant VictimAbcNameField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _remember(_current);
  }

  @override
  void dispose() {
    _number.dispose();
    _numberFocus.dispose();
    super.dispose();
  }

  /// Keep a saved name in the list (also one saved before, like "ABC 5").
  void _remember(String? name) {
    if (name == null || _names.contains(name)) return;
    _names
      ..add(name)
      ..sort((a, b) => _numberOf(a).compareTo(_numberOf(b)));
  }

  void _choose(String name, FormFieldState<String> field) {
    widget.controller?.text = name;
    widget.onChanged?.call(name);
    field.didChange(name);
    setState(() => _open = false);
  }

  /// This victim's names and the other victims', in number order.
  List<String> get _listed {
    final all = {..._names, ...widget.takenNames}.toList()
      ..sort((a, b) => _numberOf(a).compareTo(_numberOf(b)));
    return all;
  }

  void _add(FormFieldState<String> field) {
    final name = abcVictimName(_number.text);
    if (name == null) {
      setState(() => _addError = 'Enter a number');
      return;
    }
    if (_names.contains(name) || widget.takenNames.contains(name)) {
      setState(() => _addError = 'Already added');
      return;
    }
    setState(() {
      _addError = null;
      _remember(name);
      _number.clear();
    });
    _choose(name, field);
  }

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: _current,
      validator: (_) => widget.isRequired && _current == null
          ? '${widget.label} is required'
          : null,
      builder: (field) {
        final current = _current;
        final box = InkWell(
          key: const ValueKey('victim_abc_box'),
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: widget.readOnly
              ? null
              : () => setState(() {
                    _open = !_open;
                    _addError = null;
                  }),
          child: InputDecorator(
            isFocused: _open,
            decoration: widget.decoration.copyWith(
              hintText: 'Select ${widget.label}',
              errorText: field.errorText,
              suffixIcon: widget.readOnly
                  ? null
                  : Icon(
                      _open
                          ? Icons.arrow_drop_up_rounded
                          : Icons.arrow_drop_down_rounded,
                      color: AppColors.lightSubText),
            ),
            isEmpty: current == null,
            child: Text(
              current ?? '',
              style:
                  GoogleFonts.poppins(fontSize: 13, color: AppColors.lightText),
            ),
          ),
        );
        if (!_open || widget.readOnly) return box;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            box,
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: _panel(field, current),
            ),
          ],
        );
      },
    );
  }

  Widget _panel(FormFieldState<String> field, String? current) {
    final text = GoogleFonts.poppins(fontSize: 13, color: AppColors.lightText);
    return Container(
      key: const ValueKey('victim_abc_panel'),
      width: 200,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.lightBorder),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final name in _listed)
            InkWell(
              // Another victim's name: shown, not pickable
              onTap: widget.takenNames.contains(name) && name != current
                  ? null
                  : () => _choose(name, field),
              child: Container(
                color: name == current ? const Color(0xFFF1F5F9) : null,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(name,
                          style: widget.takenNames.contains(name) &&
                                  name != current
                              ? text.copyWith(color: AppColors.lightSubText)
                              : text),
                    ),
                    if (widget.takenNames.contains(name) && name != current)
                      Text('Other victim',
                          style: GoogleFonts.poppins(
                              fontSize: 11, color: AppColors.lightSubText)),
                  ],
                ),
              ),
            ),
          if (_listed.isNotEmpty)
            const Divider(height: 1, color: AppColors.lightBorder),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _addRow(field),
                if (_addError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      _addError!,
                      style: GoogleFonts.poppins(
                          fontSize: 11, color: AppColors.dangerRed),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// ABC [number] + : about 150 wide; only the outer border shows focus.
  Widget _addRow(FormFieldState<String> field) {
    final borderColor = _addError != null
        ? AppColors.dangerRed
        : (_numberFocus.hasFocus ? AppColors.navyMid : AppColors.lightBorder);
    return Container(
      height: 32,
      padding: const EdgeInsets.only(left: 8, right: 3),
      decoration: BoxDecoration(
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('ABC',
              style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.lightText)),
          const SizedBox(width: 6),
          SizedBox(
            width: 56,
            child: Focus(
              onFocusChange: (_) => setState(() {}),
              child: TextField(
                key: const ValueKey('victim_abc_number'),
                controller: _number,
                focusNode: _numberFocus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                onChanged: (_) {
                  if (_addError != null) setState(() => _addError = null);
                },
                onSubmitted: (_) => _add(field),
                style: GoogleFonts.poppins(
                    fontSize: 13, color: AppColors.lightText),
                decoration: InputDecoration(
                  hintText: 'No.',
                  hintStyle: GoogleFonts.poppins(
                      fontSize: 12, color: AppColors.lightSubText),
                  isDense: true,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 24,
            height: 24,
            child: Material(
              color: AppColors.navyDark,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                key: const ValueKey('victim_abc_add'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => _add(field),
                child: const Tooltip(
                  message: 'Add name',
                  child: Icon(Icons.add, size: 16, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
