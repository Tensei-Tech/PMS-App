// lib/widgets/dynamic_form/dynamic_person_fields.dart
// One-box controls of the Crime Against Women victim card, chosen by a
// field's field_config: Major / Minor age and pick-or-type (Religion).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import 'dynamic_form_screen.dart';

TextStyle get _textStyle =>
    GoogleFonts.poppins(fontSize: 13, color: AppColors.lightText);

/// Opens a new case form of [category] (e.g. POCSO) over the current form,
/// so Back returns to what was filled in.
void openCategoryForm(BuildContext context, String category) {
  Navigator.push(
    context,
    AppTheme.fadeSlideRoute(
      page: DynamicFormScreen(
        moduleLabel: category,
        moduleKey: 'form_1_5',
        subCategory: category,
      ),
    ),
  );
}

/// Age in one box. Empty, it offers Major | Minor; Major turns the box into
/// the age (its x brings the two options back), Minor calls [onMinor].
/// Only the age is saved.
class MajorMinorAgeField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final int adultFrom;
  final int maxDigits;
  final bool isRequired;
  final bool readOnly;
  final InputDecoration decoration;
  final ValueChanged<String>? onChanged;
  final VoidCallback onMinor;

  const MajorMinorAgeField({
    super.key,
    required this.controller,
    required this.label,
    required this.adultFrom,
    required this.decoration,
    required this.onMinor,
    this.maxDigits = 3,
    this.isRequired = false,
    this.readOnly = false,
    this.onChanged,
  });

  @override
  State<MajorMinorAgeField> createState() => _MajorMinorAgeFieldState();
}

class _MajorMinorAgeFieldState extends State<MajorMinorAgeField> {
  bool _major = false;

  void _clear() {
    widget.controller.clear();
    widget.onChanged?.call('');
    setState(() => _major = false);
  }

  Widget _option(String text, VoidCallback onTap) => Expanded(
        child: InkWell(
          onTap: onTap,
          child: Text(
            text,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: _textStyle,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // A saved age opens as the age itself
    if (!_major && widget.controller.text.trim().isEmpty && !widget.readOnly) {
      return FormField<String>(
        validator: (_) =>
            widget.isRequired ? '${widget.label} is required' : null,
        builder: (state) => InputDecorator(
          decoration: widget.decoration
              .copyWith(hintText: '', errorText: state.errorText),
          child: SizedBox(
              height: 20,
              child: Row(
                children: [
                  _option('Major', () => setState(() => _major = true)),
                  Container(width: 1, height: 14, color: AppColors.lightBorder),
                  _option('Minor', widget.onMinor),
                ],
              )),
        ),
      );
    }
    return TextFormField(
      controller: widget.controller,
      readOnly: widget.readOnly,
      autofocus: _major,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(widget.maxDigits),
      ],
      autovalidateMode: AutovalidateMode.onUnfocus,
      style: _textStyle,
      onChanged: (v) {
        // Stay on the age while it is being retyped
        _major = true;
        widget.onChanged?.call(v);
      },
      decoration: widget.readOnly
          ? widget.decoration
          : widget.decoration.copyWith(
              hintText: 'Age',
              errorMaxLines: 2,
              prefixIconConstraints: const BoxConstraints(),
              prefixIcon: Tooltip(
                message: 'Change Major / Minor',
                child: InkWell(
                  onTap: _clear,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Major',
                            style: _textStyle.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.navyMid)),
                        const SizedBox(width: 3),
                        const Icon(Icons.close,
                            size: 14, color: AppColors.lightSubText),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      validator: (v) {
        final text = v?.trim() ?? '';
        if (text.isEmpty) {
          return widget.isRequired ? '${widget.label} is required' : null;
        }
        final age = int.tryParse(text);
        if (!widget.readOnly && age != null && age < widget.adultFrom) {
          return 'Major is ${widget.adultFrom} or above';
        }
        return null;
      },
    );
  }
}

/// The religions every Religion box offers (the forms' field_config
/// 'choices' hold the same list)
const kReligionChoices = [
  'Hindu',
  'Muslim',
  'Christian',
  'Sikh',
  'Buddhist',
  'Jain',
  'Other',
];

/// A plain dropdown whose last choice ([otherLabel]) turns the same box into
/// a text box; left empty, the dropdown comes back. The text is what is saved.
/// When the choices hold their own "Other", that one opens the text box and
/// no second "Other (type)" is added.
class PickOrTypeField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final List<String> choices;
  final String otherLabel;
  final bool isRequired;
  final bool readOnly;
  final InputDecoration decoration;
  final ValueChanged<String>? onChanged;

  const PickOrTypeField({
    super.key,
    required this.controller,
    required this.label,
    required this.choices,
    required this.decoration,
    this.otherLabel = 'Other (type)',
    this.isRequired = false,
    this.readOnly = false,
    this.onChanged,
  });

  @override
  State<PickOrTypeField> createState() => _PickOrTypeFieldState();
}

class _PickOrTypeFieldState extends State<PickOrTypeField> {
  final _focus = FocusNode();
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus &&
          _typing &&
          widget.controller.text.trim().isEmpty) {
        setState(() => _typing = false);
      }
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _set(String v) {
    widget.controller.text = v;
    widget.onChanged?.call(v);
  }

  /// The choice that opens the text box: the list's own "Other", if any
  String get _typeChoice =>
      widget.choices.firstWhere((c) => c.trim().toLowerCase() == 'other',
          orElse: () => widget.otherLabel);

  String? _validate(String? v) => widget.isRequired && (v ?? '').trim().isEmpty
      ? '${widget.label} is required'
      : null;

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text.trim();
    final typed = text.isNotEmpty && !widget.choices.contains(text);
    if (_typing || typed || widget.readOnly) {
      return TextFormField(
        controller: widget.controller,
        focusNode: _focus,
        autofocus: _typing,
        readOnly: widget.readOnly,
        style: _textStyle,
        decoration:
            widget.decoration.copyWith(hintText: 'Type ${widget.label}'),
        onChanged: (v) {
          _typing = true;
          widget.onChanged?.call(v);
        },
        validator: _validate,
      );
    }
    final allChoices = {...widget.choices, _typeChoice}.toList();
    return DropdownButtonFormField<String>(
      // Rebuilt when the saved value arrives after the first build
      key: ValueKey(text),
      isExpanded: true,
      isDense: true,
      dropdownColor: Colors.white,
      borderRadius: BorderRadius.circular(12),
      menuMaxHeight: AppTheme.dropdownMaxHeight(context),
      icon: const Icon(Icons.keyboard_arrow_down_rounded,
          size: 20, color: AppColors.lightSubText),
      iconSize: 18,
      initialValue: text.isEmpty ? null : text,
      style: _textStyle,
      hint: Text('Select ${widget.label}',
          overflow: TextOverflow.ellipsis, style: widget.decoration.hintStyle),
      selectedItemBuilder: (_) => [
        for (final c in allChoices)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(c, overflow: TextOverflow.ellipsis, style: _textStyle),
          ),
      ],
      items: [
        for (var i = 0; i < allChoices.length; i++)
          DropdownMenuItem(
            value: allChoices[i],
            child: AppTheme.dropdownItemChild(
              allChoices[i],
              showDivider: i < allChoices.length - 1,
            ),
          ),
      ],
      onChanged: (v) {
        final other = v == _typeChoice;
        _set(other ? '' : v ?? '');
        setState(() => _typing = other);
      },
      // A dense dropdown is at least 24 high: 2 less above and below keeps
      // it level with a text box
      decoration: widget.decoration.copyWith(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 7)),
      validator: _validate,
    );
  }
}
