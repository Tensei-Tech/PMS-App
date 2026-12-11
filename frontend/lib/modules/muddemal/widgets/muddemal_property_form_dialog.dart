// ignore_for_file: deprecated_member_use
// lib/modules/muddemal/widgets/muddemal_property_form_dialog.dart
// Add / Edit Property form, drawn entirely from the backend's `property_form`
// config (see backend migration muddemal 0006): titles, buttons, sections,
// fields, labels, rows, defaults and where each value is saved. The chosen
// Type of Property adds its own fields (MuddemalFieldDefinition).

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../providers/auth_provider.dart';
import '../../../services/dynamic_options_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/dynamic_form/dynamic_field_model.dart';
import '../../../widgets/dynamic_form/dynamic_repeating_group_widget.dart';
import '../models/muddemal_visibility.dart';
import '../models/muddemal_models.dart';
import '../providers/muddemal_provider.dart';

/// One field of the form, from the config or from a Type of Property.
class _FieldSpec {
  final String key;
  final String label;
  final String type;
  final bool required;
  final bool extra; // saved in extra_fields, not in a column
  final int? row;
  final int flex;
  final String? defaultValue;
  final List<String> options;
  final String? optionsSource;
  final String? compute;
  final String? showIfField;
  final List<String> showIfValues;
  final String? hint;
  final String? icon;
  final bool searchable; // choices picked from a list with a search box
  final bool hidden; // kept and sent, never shown (e.g. the Muddemal category)

  // A field of a case form list (section form_list, e.g. the Theft form's
  // stolen property): its value is kept in that list's one item
  final String? listKey;
  final String? optionsUrl; // dropdown choices from /api/options/...
  final String? dependsOnKey;
  final String? dependsOnValue;
  final List<String>? showForTypes; // field_config show_for_types
  final List<String> productOf; // field_config product_of
  final bool sumValue; // field_config sum_value: part of the item's value
  final bool pickerOther; // type_pickers other: a box to type any value
  final String? pickerOtherLabel;

  const _FieldSpec({
    required this.key,
    required this.label,
    required this.type,
    this.required = false,
    this.extra = true,
    this.row,
    this.flex = 1,
    this.defaultValue,
    this.options = const [],
    this.optionsSource,
    this.compute,
    this.showIfField,
    this.showIfValues = const [],
    this.hint,
    this.icon,
    this.searchable = false,
    this.hidden = false,
    this.listKey,
    this.optionsUrl,
    this.dependsOnKey,
    this.dependsOnValue,
    this.showForTypes,
    this.productOf = const [],
    this.sumValue = false,
    this.pickerOther = false,
    this.pickerOtherLabel,
  });

  /// A case form list's field as the Theft form shows it for the item's
  /// [type]: that type's label (type_labels) and, where it has one, its
  /// picker (type_pickers: notes, animals, wires, ...) as a dropdown.
  factory _FieldSpec.fromListField(
      DynamicFieldDef f, String listKey, String type, bool required) {
    final config = f.fieldConfig ?? const <String, dynamic>{};
    String? forType(Object? byType) {
      if (byType is! Map) return null;
      final v = byType[type];
      return v == null ? null : '$v';
    }

    final pickers = config['type_pickers'];
    final picker =
        pickers is Map && pickers[type] is Map ? pickers[type] as Map : null;
    final choices = <String>[
      for (final e in (picker?['choices'] as List? ?? const []))
        if (e is List && e.length == 2 && e[1] is List)
          // An animal and its words, saved as the Theft form saves them
          for (final w in e[1] as List) '${e[0]} · $w'
        else if ('$e'.trim().isNotEmpty)
          '$e'.trim(),
    ];
    final label = (forType(config['type_labels']) ?? f.fieldLabel)
        .replaceFirst(RegExp(r'^\s*\d+\.\s*'), '') // no "1. " numbering
        .trim();
    final src = f.optionsSource?.trim() ?? '';
    final showFor = config['show_for_types'];
    final productOf = config['product_of'];

    return _FieldSpec(
      key: f.fieldKey,
      label: label,
      type: picker != null
          ? 'picker'
          : switch (f.fieldType) {
              'checkbox' => 'checkbox',
              'date' => 'date',
              'number' => 'number',
              'textarea' => 'textarea',
              'dropdown' => 'dropdown',
              _ => 'text',
            },
      required: required,
      options: picker != null ? choices : f.options,
      optionsUrl: picker == null && src.startsWith('/') ? src : null,
      listKey: listKey,
      dependsOnKey: f.dependsOnFieldKey,
      dependsOnValue: f.dependsOnValue,
      showForTypes:
          showFor is List ? [for (final t in showFor) '$t'.trim()] : null,
      productOf:
          productOf is List ? [for (final k in productOf) '$k'] : const [],
      sumValue: config['sum_value'] == true,
      pickerOther: picker?['other'] == true,
      pickerOtherLabel: picker?['other_label']?.toString(),
      hint: picker?['other_hint']?.toString(),
    );
  }

  /// The same field on line [row] of its section
  _FieldSpec onRow(int row) => _FieldSpec(
        key: key,
        label: label,
        type: type,
        required: required,
        extra: extra,
        row: row,
        flex: flex,
        defaultValue: defaultValue,
        options: options,
        optionsSource: optionsSource,
        compute: compute,
        showIfField: showIfField,
        showIfValues: showIfValues,
        hint: hint,
        icon: icon,
        searchable: searchable,
        hidden: hidden,
        listKey: listKey,
        optionsUrl: optionsUrl,
        dependsOnKey: dependsOnKey,
        dependsOnValue: dependsOnValue,
        showForTypes: showForTypes,
        productOf: productOf,
        sumValue: sumValue,
        pickerOther: pickerOther,
        pickerOtherLabel: pickerOtherLabel,
      );

  factory _FieldSpec.fromConfig(Map f) {
    final showIf = f['show_if'] is Map ? f['show_if'] as Map : const {};
    return _FieldSpec(
      key: '${f['key'] ?? ''}',
      label: '${f['label'] ?? f['key'] ?? ''}',
      type: '${f['type'] ?? 'text'}'.toLowerCase(),
      required: f['required'] == true,
      extra: f['store'] != 'column',
      row: f['row'] is num ? (f['row'] as num).toInt() : null,
      flex: f['flex'] is num ? (f['flex'] as num).toInt() : 1,
      defaultValue: f['default']?.toString(),
      options: f['options'] is List
          ? (f['options'] as List).map((e) => '$e').toList()
          : const [],
      optionsSource: f['options_source']?.toString(),
      compute: f['compute']?.toString(),
      showIfField: showIf['field']?.toString(),
      showIfValues: showIf['in'] is List
          ? (showIf['in'] as List).map((e) => '$e'.toUpperCase()).toList()
          : const [],
      hint: f['hint']?.toString(),
      icon: f['icon']?.toString(),
      searchable: f['searchable'] == true,
      hidden: f['hidden'] == true,
    );
  }

  /// A Type of Property's own field: always kept in extra_fields.
  factory _FieldSpec.fromCategoryField(DynamicFieldDef f) {
    final label = f.fieldLabel.trim().isNotEmpty
        ? f.fieldLabel.trim()
        : f.fieldKey
            .split('_')
            .where((w) => w.isNotEmpty)
            .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
            .join(' ');
    return _FieldSpec(
      key: f.fieldKey,
      label: label,
      type: f.fieldType,
      required: f.isRequired,
      defaultValue:
          f.defaultValue ?? f.fieldConfig?['default_value']?.toString(),
      options: f.options,
    );
  }

  bool get isText => const {
        'text',
        'textarea',
        'number',
        'decimal',
        'date',
        'picker'
      }.contains(type);
}

class MuddemalPropertyFormDialog extends StatefulWidget {
  final MuddemalPropertyItem? existingProperty;

  const MuddemalPropertyFormDialog({super.key, this.existingProperty});

  @override
  State<MuddemalPropertyFormDialog> createState() =>
      _MuddemalPropertyFormDialogState();
}

class _MuddemalPropertyFormDialogState
    extends State<MuddemalPropertyFormDialog> {
  /// Screen text, or what the server's screen_text setting puts for it
  String _t(String text) => context.read<MuddemalProvider>().screenText(text);

  final _formKey = GlobalKey<FormState>();

  /// Every field's value by key; text fields also have a controller
  final Map<String, dynamic> _values = {};
  final Map<String, TextEditingController> _controllers = {};
  bool _initialised = false;
  bool _isSubmitting = false;

  bool get _editing => widget.existingProperty != null;

  /// The registers this officer may pick, by the station hierarchy (own
  /// cases only for PC to ASI); a property being edited keeps its register
  List<MuddemalRegisterHeader> _visibleRegisters(MuddemalProvider provider) {
    final auth = context.read<AuthProvider>();
    final current = widget.existingProperty?.registerNo;
    return provider.formRegisters
        .where((r) =>
            r.registerNo == current || MuddemalVisibility.register(auth, r))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initialise();
      if (!_editing) {
        context
            .read<MuddemalProvider>()
            .loadFormRegisters()
            .then((_) => _pickDefaultRegister());
      }
    });
  }

  /// The active register if the list has it, else the first; never replaces a pick.
  void _pickDefaultRegister() {
    if (!mounted) return;
    final provider = context.read<MuddemalProvider>();
    final f = _configFields.where((f) => f.type == 'register').firstOrNull;
    final list = _visibleRegisters(provider);
    if (f == null || list.isEmpty) return;
    final current = _values[f.key];
    if (list.any((r) => r.id == current)) return;
    final active = provider.activeRegister?.id;
    setState(() => _values[f.key] =
        list.any((r) => r.id == active) ? active : list.first.id);
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ── Config ──────────────────────────────────────────────────────────────

  Map get _form {
    final raw = context.read<MuddemalProvider>().configs['property_form'];
    return raw is Map ? raw : const {};
  }

  String _text(String key) => '${_form[key] ?? ''}';

  String _message(String key) {
    final messages = _form['messages'];
    return messages is Map ? '${messages[key] ?? ''}' : '';
  }

  List<Map> get _sections => [
        for (final s in (_form['sections'] as List? ?? const []))
          if (s is Map && !(_editing && s['hide_on_edit'] == true)) s,
      ];

  List<_FieldSpec> _sectionFields(Map section) => [
        for (final f in (section['fields'] as List? ?? const []))
          if (f is Map) _FieldSpec.fromConfig(f),
        ..._sectionListFields(section),
      ];

  // ── Case form lists shown as sections (section form_list) ──────────────

  Object? _formListsRaw;
  Map<String, List<DynamicFieldDef>> _formListsParsed = const {};

  /// The config's form_lists: each list first, then its fields
  Map<String, List<DynamicFieldDef>> get _formLists {
    final raw = context.read<MuddemalProvider>().configs['form_lists'];
    if (!identical(raw, _formListsRaw)) {
      _formListsRaw = raw;
      _formListsParsed = {
        if (raw is Map)
          for (final e in raw.entries)
            '${e.key}': [
              for (final m in (e.value is List ? e.value as List : const []))
                if (m is Map)
                  DynamicFieldDef.fromJson(Map<String, dynamic>.from(m)),
            ],
      };
    }
    return _formListsParsed;
  }

  Map<String, dynamic> _listConfig(String listKey) =>
      _formLists[listKey]?.firstOrNull?.fieldConfig ?? const {};

  String? _listTypeKey(String listKey) {
    final k = '${_listConfig(listKey)['type_field'] ?? ''}'.trim();
    return k.isEmpty ? null : k;
  }

  /// The item's type; none picked yet shows the list's untyped_as fields
  String _listType(String listKey) {
    final k = _listTypeKey(listKey);
    final t = k == null ? '' : '${_values[k] ?? ''}'.trim();
    return t.isNotEmpty
        ? t
        : '${_listConfig(listKey)['untyped_as'] ?? ''}'.trim();
  }

  static List<String> _strings(Object? raw) =>
      [for (final e in (raw is List ? raw : const [])) '$e'];

  /// The list's fields this section shows: its form_list_keys, or the
  /// fields no other section of the list names; never the Recovered
  /// Property part
  List<_FieldSpec> _sectionListFields(Map section) {
    if (_widgetList(section) != null) return const []; // the widget has them
    final listKey = '${section['form_list'] ?? ''}'.trim();
    final defs = listKey.isEmpty ? null : _formLists[listKey];
    if (defs == null || defs.length < 2) return const [];
    final only = section['form_list_keys'] is List
        ? _strings(section['form_list_keys']).toSet()
        : null;
    final claimed = <String>{
      for (final s in (_form['sections'] as List? ?? const []))
        if (s is Map &&
            s['form_list'] == listKey &&
            s['form_list_keys'] is List)
          ..._strings(s['form_list_keys']),
    };
    final required = _strings(section['form_list_required']).toSet();
    final type = _listType(listKey);
    return [
      for (final d in defs.skip(1))
        if (d.fieldConfig?['part'] != 'recovery' &&
            (only != null
                ? only.contains(d.fieldKey)
                : !claimed.contains(d.fieldKey)))
          _FieldSpec.fromListField(
              d, listKey, type, required.contains(d.fieldKey)),
    ];
  }

  // ── A case form list drawn with its own widget (form_list_widget) ───────

  /// The section's list (the list first, then its fields) when the section
  /// draws it with the case form's own widget, as the Theft form does
  List<DynamicFieldDef>? _widgetList(Map section) {
    if (section['form_list_widget'] != true) return null;
    final defs = _formLists['${section['form_list'] ?? ''}'.trim()];
    return defs == null || defs.length < 2 ? null : defs;
  }

  /// Sections drawing a list with its widget, with their list
  Iterable<(Map, List<DynamicFieldDef>)> get _widgetSections sync* {
    for (final s in _sections) {
      final defs = _widgetList(s);
      if (defs != null) yield (s, defs);
    }
  }

  List<Map<String, dynamic>> _widgetRows(String listKey) => [
        for (final r
            in (_values[listKey] is List ? _values[listKey] as List : const []))
          if (r is Map) Map<String, dynamic>.from(r),
      ];

  /// form_list_required: the list needs an item with a type
  bool _widgetListMissing(Map section, List<DynamicFieldDef> defs) {
    if (section['form_list_required'] != true) return false;
    final typeKey = '${defs.first.fieldConfig?['type_field'] ?? ''}';
    return !_widgetRows(defs.first.fieldKey)
        .any((r) => typeKey.isEmpty || '${r[typeKey] ?? ''}'.trim().isNotEmpty);
  }

  /// Whether an item shows a field, as the Theft form decides it
  static bool _rowShows(DynamicFieldDef group, List<DynamicFieldDef> fields,
      DynamicFieldDef f, Map row,
      [int depth = 0]) {
    final config = group.fieldConfig ?? const {};
    final typeKey = '${config['type_field'] ?? ''}';
    var type = '${row[typeKey] ?? ''}'.trim();
    if (type.isEmpty) type = '${config['untyped_as'] ?? ''}'.trim();
    final showFor = f.fieldConfig?['show_for_types'];
    if (showFor is List) {
      return showFor
          .any((t) => '$t'.trim().toLowerCase() == type.toLowerCase());
    }
    final parentKey = f.dependsOnFieldKey?.trim() ?? '';
    if (parentKey.isEmpty) return true;
    final raw = parentKey == typeKey ? type : row[parentKey];
    if (raw == null || depth > 5) return false;
    final parent = fields.where((p) => p.fieldKey == parentKey).firstOrNull;
    if (parent != null && !_rowShows(group, fields, parent, row, depth + 1)) {
      return false;
    }
    return dependsOnValueMatches(raw, f.dependsOnValue);
  }

  /// As the Theft form shows a list field for the item's type
  bool _listFieldVisible(_FieldSpec f) {
    final listKey = f.listKey!;
    final type = _listType(listKey).toLowerCase();
    if (f.showForTypes != null) {
      return f.showForTypes!.any((t) => t.toLowerCase() == type);
    }
    final parentKey = f.dependsOnKey?.trim() ?? '';
    if (parentKey.isEmpty) return true;
    // Fields of a type (Other Property Type, Metal...) wait for the type pick
    final raw = _values[parentKey];
    if (raw == null) return false;
    final parent = _configFields
        .where((p) => p.key == parentKey && p.listKey == listKey)
        .firstOrNull;
    if (parent != null && parent.key != f.key && !_listFieldVisible(parent)) {
      return false;
    }
    return dependsOnValueMatches(raw, f.dependsOnValue);
  }

  /// Dropdown choices from an options route, as they arrive
  final Map<String, List<String>> _urlOptions = {};

  void _loadUrlOptions() {
    final urls = {
      for (final f in _configFields)
        if (f.optionsUrl != null) f.optionsUrl!
    };
    for (final url in urls.where((u) => !_urlOptions.containsKey(u))) {
      _urlOptions[url] = const [];
      DynamicOptionsService().fetchOptions(url).then((opts) {
        if (mounted) setState(() => _urlOptions[url] = opts);
      }).catchError((_) {});
    }
  }

  /// Picker fields with "Other" chosen, before anything is typed
  final Set<String> _pickerOther = {};
  static const String _otherChoice = '\u0000other';

  static final RegExp _plainAmount = RegExp(r'^\s*₹?\s*\d[\d,]*(\.\d+)?\s*$');

  /// First number in a value ("₹50,000 / USD 500" -> 50000)
  static double _amount(dynamic v) {
    final m = RegExp(r'\d[\d,]*(\.\d+)?').firstMatch('${v ?? ''}');
    return m == null
        ? 0
        : double.tryParse(m.group(0)!.replaceAll(',', '')) ?? 0;
  }

  /// The list's one item, of its fields shown now
  Map<String, dynamic> _listRow(String listKey) {
    final row = <String, dynamic>{};
    for (final f in _configFields) {
      if (f.listKey != listKey || !_listFieldVisible(f)) continue;
      final v = _values[f.key];
      if (f.type == 'checkbox') {
        if (v == true) row[f.key] = true;
      } else if ('${v ?? ''}'.trim().isNotEmpty) {
        row[f.key] = '$v'.trim();
      }
    }
    return row;
  }

  List<_FieldSpec> get _configFields =>
      [for (final s in _sections) ..._sectionFields(s)];

  /// Whether the form has a Category-Specific Information section
  bool get _hasCategorySection =>
      _sections.any((s) => s['kind'] == 'category_fields');

  /// The type's own fields, shown also when it borrows a case form list;
  /// none when the form has no section for them
  List<_FieldSpec> get _categoryFields => !_hasCategorySection
      ? const []
      : context
          .read<MuddemalProvider>()
          .currentCategoryFields
          .map(_FieldSpec.fromCategoryField)
          .toList();

  /// The case form list the type borrows (e.g. the Theft form's stolen
  /// property list): the list first, then its fields
  List<DynamicFieldDef> get _formList =>
      context.read<MuddemalProvider>().currentFormList;

  /// The borrowed list's one item, as the Theft form's widget keeps it
  List<Map<String, dynamic>> get _formListRows {
    final raw = _formList.isEmpty ? null : _values[_formList.first.fieldKey];
    return [
      for (final r in (raw is List ? raw : const []))
        if (r is Map) Map<String, dynamic>.from(r),
    ];
  }

  /// The item's name and value fill in Description and Total Value when
  /// those are still empty or were filled from the item before.
  void _onFormListChanged(List<Map<String, dynamic>> rows) {
    final group = _formList.first;
    final config = group.fieldConfig ?? const {};
    final row = rows.firstOrNull ?? const <String, dynamic>{};
    final valueKeys = {
      for (final f in _formList.skip(1))
        if (f.fieldConfig?['sum_value'] == true) f.fieldKey,
    };
    final name = '${row[config['name_field']] ?? ''}'.trim();
    final value = valueKeys.fold<double>(
        0,
        (sum, k) =>
            sum +
            (double.tryParse('${row[k] ?? ''}'.replaceAll(',', '')) ?? 0));

    setState(() {
      _values[group.fieldKey] = rows;
      for (final (key, text) in [
        ('description', name),
        ('total_item_value', value > 0 ? value.toStringAsFixed(2) : ''),
      ]) {
        final f = _configFields.where((f) => f.key == key).firstOrNull;
        if (f == null || text.isEmpty) continue;
        final current = '${_values[key] ?? ''}'.trim();
        final filled = _filledFromItem[key];
        if (current.isEmpty ||
            current == filled ||
            (key == 'total_item_value' &&
                (double.tryParse(current) ?? 0) == 0)) {
          _setValue(f, text);
          _filledFromItem[key] = text;
        }
      }
    });
  }

  /// What Description / Total Value were last filled with from the item
  final Map<String, String> _filledFromItem = {};

  // ── Values ──────────────────────────────────────────────────────────────

  void _initialise() {
    final provider = context.read<MuddemalProvider>();
    if (_initialised || _form.isEmpty) return; // done, or still loading
    final p = widget.existingProperty;

    for (final f in _configFields) {
      dynamic value;
      if (p != null) {
        value = switch (f.type) {
          'register' => p.muddemalRecordId,
          'category' => p.categoryCode,
          _ when f.listKey != null => _savedListItem(p, f.listKey!)[f.key],
          _ => f.extra ? p.categoryAttributes[f.key] : p.raw[f.key],
        };
      } else {
        value = switch (f.type) {
          'register' => provider.activeRegister?.id ??
              _visibleRegisters(provider).firstOrNull?.id,
          'category' => provider.categories
                  .where((c) => c.categoryCode == f.defaultValue)
                  .firstOrNull
                  ?.categoryCode ??
              provider.categories.firstOrNull?.categoryCode,
          _ => f.defaultValue == 'today'
              ? DateFormat('yyyy-MM-dd').format(DateTime.now())
              : f.defaultValue,
        };
        if (value == null && f.type == 'dropdown' && f.required) {
          value = _options(f).keys.firstOrNull;
        }
      }
      _setValue(f, value);
    }
    if (p != null) {
      // The Type of Property's own answers, before its fields arrive
      p.categoryAttributes.forEach((k, v) => _values.putIfAbsent(k, () => v));
    }

    setState(() => _initialised = true);
    _loadUrlOptions();
    if (p == null) _pickDefaultRegister();
    final category = _categoryCode;
    if (category != null) _loadCategoryFields(category);
  }

  /// A saved property's item of a case form list (extra_fields[list][0])
  static Map _savedListItem(MuddemalPropertyItem p, String listKey) {
    final raw = p.categoryAttributes[listKey];
    final first = raw is List ? raw.firstOrNull : null;
    return first is Map ? first : const {};
  }

  void _setValue(_FieldSpec f, dynamic value) {
    if (f.type == 'checkbox') {
      _values[f.key] = value == true ||
          const {'true', 'yes', '1'}.contains('$value'.trim().toLowerCase());
    } else if (f.isText) {
      final text = value == null ? '' : '$value';
      _values[f.key] = text;
      final ctrl = _controllers.putIfAbsent(f.key, TextEditingController.new);
      if (ctrl.text != text) ctrl.text = text;
    } else {
      _values[f.key] = value;
    }
  }

  String? get _categoryCode {
    final f = _configFields.where((f) => f.type == 'category').firstOrNull;
    final v = f == null ? null : _values[f.key];
    return v?.toString();
  }

  /// The config's `fields_from` on the category fields section: every type
  /// then shows that one type's fields instead of its own.
  String? get _fieldsFrom {
    for (final s in _sections) {
      final from = '${s['fields_from'] ?? ''}'.trim();
      if (s['kind'] == 'category_fields' && from.isNotEmpty) return from;
    }
    return null;
  }

  void _loadCategoryFields(String code) {
    if (!_hasCategorySection) return; // nowhere to show them
    context
        .read<MuddemalProvider>()
        .loadCategoryFields(_fieldsFrom ?? code)
        .then((fields) {
      if (!mounted) return;
      setState(() {
        for (final f in fields.map(_FieldSpec.fromCategoryField)) {
          final existing = _values[f.key];
          _setValue(f, existing ?? f.defaultValue);
          if (_values[f.key] == null && f.type == 'dropdown' && f.required) {
            _values[f.key] = f.options.firstOrNull;
          }
        }
      });
    });
  }

  void _onChanged(_FieldSpec f, dynamic value) {
    setState(() {
      final before = _values[f.key];
      _values[f.key] = value;
      if (f.type == 'category' && value != null) {
        _loadCategoryFields('$value');
      }
      final listKey = f.listKey;
      if (listKey != null) {
        // A new type is a new item: the old type's answers go
        if (f.key == _listTypeKey(listKey) && '$before' != '$value') {
          for (final t in _configFields) {
            if (t.listKey == listKey && t.key != f.key) _setValue(t, null);
          }
          _pickerOther.clear();
        }
        _fillProducts(listKey, f.key);
      }
      // Fill in fields computed from this one, e.g. Quantity x Unit Value
      for (final target in _configFields.where((t) => t.compute != null)) {
        final parts = target.compute!.split('*').map((s) => s.trim()).toList();
        if (!parts.contains(f.key)) continue;
        final product = parts.fold<double>(
            1, (acc, k) => acc * (double.tryParse('${_values[k]}') ?? 0));
        if (product > 0) _setValue(target, product.toStringAsFixed(2));
      }
    });
  }

  /// field_config product_of, as in the Theft form: Cash note x count fills
  /// in the total once each is a plain amount; it can still be typed over
  void _fillProducts(String listKey, String changedKey) {
    for (final t in _configFields) {
      if (t.listKey != listKey || !t.productOf.contains(changedKey)) continue;
      if (!_listFieldVisible(t)) continue;
      var product = 1.0;
      var ok = true;
      for (final k in t.productOf) {
        final v = '${_values[k] ?? ''}';
        if (!_plainAmount.hasMatch(v)) {
          ok = false;
          break;
        }
        product *= _amount(v);
      }
      if (!ok) continue;
      final inr = NumberFormat.decimalPattern('en_IN');
      _setValue(
          t,
          product == product.roundToDouble()
              ? '₹${inr.format(product.round())}'
              : '₹${inr.format(product)}');
    }
  }

  bool _visible(_FieldSpec f) {
    if (f.listKey != null) return _listFieldVisible(f);
    if (f.showIfField == null) return true;
    final values = <String>{'${_values[f.showIfField]}'.toUpperCase()};
    // A Type of Property also matches by its name
    final source =
        _configFields.where((s) => s.key == f.showIfField).firstOrNull;
    if (source?.type == 'category') {
      final cat = context
          .read<MuddemalProvider>()
          .categories
          .where((c) => c.categoryCode == _values[f.showIfField])
          .firstOrNull;
      if (cat != null) values.add(cat.categoryName.trim().toUpperCase());
    }
    return f.showIfValues.any(values.contains);
  }

  /// Dropdown choices: {value sent: label shown}
  Map<String, String> _options(_FieldSpec f) {
    if (f.optionsUrl != null) {
      final opts = f.options.isNotEmpty
          ? f.options
          : (_urlOptions[f.optionsUrl] ?? const <String>[]);
      return {for (final o in opts) o: o};
    }
    if (f.optionsSource == null) return {for (final o in f.options) o: o};
    final raw = context.read<MuddemalProvider>().configs[f.optionsSource];
    return {
      for (final o in (raw is List ? raw : const []))
        if (o is Map)
          '${o['code'] ?? o['value'] ?? o['label']}':
              '${o['label'] ?? o['code'] ?? o['value']}'
        else
          '$o': '$o',
    };
  }

  dynamic _payloadValue(_FieldSpec f) {
    final v = _values[f.key];
    return switch (f.type) {
      'number' => int.tryParse('${v ?? ''}'.trim()) ??
          (double.tryParse('${v ?? ''}'.trim()) ?? 0).round(),
      'decimal' => double.tryParse('${v ?? ''}'.trim()) ?? 0.0,
      'checkbox' => v == true,
      'date' => '${v ?? ''}'.trim().isEmpty ? null : '$v'.trim(),
      'text' || 'textarea' => '${v ?? ''}'.trim(),
      _ => v,
    };
  }

  // ── Submit ──────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);

    final provider = context.read<MuddemalProvider>();
    final payload = <String, dynamic>{};
    final extra = <String, dynamic>{};

    for (final f in _configFields.where(_visible)) {
      if (f.listKey != null) continue; // kept in the list's item, below
      final value = _payloadValue(f);
      // Editing keeps its register; with none picked the provider makes one
      if (f.type == 'register' && (_editing || value == null)) continue;
      if (f.type == 'category') {
        payload['category_code'] = value;
        final cat = provider.categories
            .where((c) => c.categoryCode == value)
            .firstOrNull;
        if (cat != null) payload['property_category'] = cat.id;
      } else if (f.extra) {
        if (value != null && '$value'.isNotEmpty) extra[f.key] = value;
      } else {
        payload[f.key] = value;
      }
    }
    for (final f in _categoryFields) {
      final value = _payloadValue(f);
      if (value != null && '$value'.isNotEmpty) extra[f.key] = value;
    }
    final rows = _formListRows;
    if (rows.isNotEmpty) extra[_formList.first.fieldKey] = rows;
    // Case form lists shown as sections: one item each, as the case form
    // keeps it; Description and Total Value come from it unless the form
    // asks for them itself
    for (final listKey in {
      for (final f in _configFields)
        if (f.listKey != null) f.listKey!
    }) {
      final row = _listRow(listKey);
      if (row.isEmpty) continue;
      extra[listKey] = [row];
      final typeKey = _listTypeKey(listKey);
      final type = '${row[typeKey] ?? ''}';
      final name = '${row[_listConfig(listKey)['name_field']] ?? ''}';
      final other = _configFields
          .where((f) =>
              f.listKey == listKey &&
              f.dependsOnKey == typeKey &&
              f.type == 'text' &&
              row.containsKey(f.key))
          .map((f) => '${row[f.key]}')
          .firstOrNull;
      final kind = (other ?? '').isNotEmpty ? other! : type;
      payload.putIfAbsent(
          'description',
          () => [
                if (name.isNotEmpty) name,
                if (kind.isNotEmpty && kind != name) kind,
              ].join(' · '));
      final value = _configFields
          .where((f) => f.listKey == listKey && f.sumValue)
          .fold<double>(0, (s, f) => s + _amount(row[f.key]));
      payload.putIfAbsent('unit_value', () => value);
      payload.putIfAbsent('total_item_value', () => value);
    }
    // Lists drawn with their widget: every item, as the case form keeps
    // them; Description is the items' names and Total Value their values
    for (final (_, defs) in _widgetSections) {
      final group = defs.first;
      final fields = defs.skip(1).toList();
      final rows = _widgetRows(group.fieldKey);
      if (rows.isEmpty) continue;
      extra[group.fieldKey] = rows;
      final config = group.fieldConfig ?? const {};
      final names = [
        for (final r in rows)
          if ('${r[config['name_field']] ?? ''}'.trim().isNotEmpty)
            '${r[config['name_field']]}'.trim()
          else if ('${r[config['type_field']] ?? ''}'.trim().isNotEmpty)
            '${r[config['type_field']]}'.trim(),
      ];
      final value = rows.fold<double>(
          0,
          (sum, r) =>
              sum +
              fields
                  .where((f) =>
                      f.fieldConfig?['sum_value'] == true &&
                      _rowShows(group, fields, f, r))
                  .fold<double>(0, (s, f) => s + _amount(r[f.fieldKey])));
      payload.putIfAbsent('description', () => names.join(', '));
      payload.putIfAbsent('unit_value', () => value);
      payload.putIfAbsent('total_item_value', () => value);
    }
    payload['extra_fields'] = extra;

    bool ok;
    if (_editing) {
      final p = widget.existingProperty!;
      if (p.muddemalRecordId > 0) {
        payload['muddemal_record'] = p.muddemalRecordId;
      }
      ok = await provider.updateProperty(p.id, payload);
    } else {
      ok = await provider.addProperty(payload) != null;
    }
    if (ok) provider.loadProperties();

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (ok) {
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_message(_editing ? 'updated' : 'added')),
        backgroundColor: AppColors.successGreen,
      ));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(provider.errorMessage ?? _message('failed')),
        backgroundColor: AppColors.dangerRed,
      ));
    }
  }

  // ── Tabs ────────────────────────────────────────────────────────────────

  /// The tab shown; the sections as tabs, like the common case form
  int _tab = 0;

  /// After a Submit with missing answers, tabs with one show a red mark
  bool _triedSubmit = false;

  /// What a section shows now, or null when it has nothing to show
  List<_FieldSpec>? _shownFields(Map section) {
    if (section['kind'] == 'category_fields') return _categoryFields;
    final provider = context.read<MuddemalProvider>();
    final fields = _sectionFields(section)
        .where((f) => !f.hidden)
        .where(_visible)
        .where((f) =>
            f.type != 'register' || _visibleRegisters(provider).isNotEmpty)
        .toList();
    // A case form list's fields two to a line, in their order
    var n = 0;
    final laid = [
      for (final f in fields) f.listKey == null ? f : f.onRow(1000 + n++ ~/ 2),
    ];
    // A list drawn with its widget always has something to show
    return laid.isEmpty && _widgetList(section) == null ? null : laid;
  }

  /// A titled section opens a tab; an untitled one (e.g. Remarks) joins the
  /// tab before it.
  List<({String title, List<Map> sections})> get _tabs {
    final out = <({String title, List<Map> sections})>[];
    for (final s in _sections) {
      if (_shownFields(s) == null) continue;
      final title = '${s['title'] ?? ''}'.trim();
      if (title.isEmpty && out.isNotEmpty) {
        out.last.sections.add(s);
      } else {
        out.add((title: title, sections: [s]));
      }
    }
    return out;
  }

  bool _tabHasMissing(({String title, List<Map> sections}) tab) =>
      tab.sections.any((s) {
        final defs = _widgetList(s);
        if (defs != null && _widgetListMissing(s, defs)) return true;
        return (_shownFields(s) ?? const []).any((f) =>
            f.required &&
            f.type != 'checkbox' &&
            '${_values[f.key] ?? ''}'.trim().isEmpty);
      });

  void _goTo(int tab) => setState(() => _tab = tab);

  /// Submit checks every tab: the first with a missing answer opens, with
  /// its boxes marked.
  void _onSubmitPressed() {
    final tabs = _tabs;
    final bad = tabs.indexWhere(_tabHasMissing);
    setState(() {
      _triedSubmit = true;
      if (bad >= 0) _tab = bad;
    });
    if (bad >= 0) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _formKey.currentState?.validate());
      return;
    }
    _submit();
  }

  String _navText(String key, String fallback) {
    final t = _text(key);
    return t.isEmpty ? fallback : t;
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MuddemalProvider>();
    if (!_initialised && _form.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_initialised) _initialise();
      });
    }

    final registerId = _values[
        _configFields.where((f) => f.type == 'register').firstOrNull?.key];
    final selectedReg = _visibleRegisters(provider)
            .where((r) =>
                r.id ==
                (registerId ?? widget.existingProperty?.muddemalRecordId))
            .firstOrNull ??
        provider.activeRegister;

    var title = _text(_editing ? 'title_edit' : 'title_add');
    final cr = widget.existingProperty?.displayCrNumber ?? '';
    if (_editing && cr.isNotEmpty) title = '$title ($cr)';
    final subtitle = selectedReg != null
        ? 'CR: ${selectedReg.crNumberSnapshot} | ${selectedReg.stationName}'
        : provider.fillDynamicInfoLabel;

    final ready = _form.isNotEmpty && _initialised;
    final tabs = ready ? _tabs : const <({String title, List<Map> sections})>[];
    final current = tabs.isEmpty ? 0 : _tab.clamp(0, tabs.length - 1);

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: AppColors.navyDark, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark)),
            Text(subtitle,
                style: GoogleFonts.poppins(
                    fontSize: 11, color: AppColors.lightSubText)),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.lightBorder),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 12),
            child: Form(
              key: _formKey,
              child: tabs.isEmpty
                  ? Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: _arrowGutter),
                      child: _formNotReady(provider),
                    )
                  : _folderTabPanel(tabs, current, provider),
            ),
          ),
        ),
      ),
      bottomNavigationBar: tabs.isEmpty ? null : _footer(tabs.length, current),
    );
  }

  Widget _formNotReady(MuddemalProvider provider) {
    if (_form.isNotEmpty || provider.configs.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    // The database has no `property_form` (run the muddemal migrations).
    // Its own messages live in that config, so this one line cannot.
    return _note(_t('The property form is not set up yet.'));
  }

  static const double _tabHeight = 42;
  static const double _arrowGutter = 38;

  /// The common case form's folder tabs: the open tab solid navy, the box
  /// below it, round ‹ › arrows at the sides.
  Widget _folderTabPanel(List<({String title, List<Map> sections})> tabs,
      int current, MuddemalProvider provider) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 1000;
    const radius = Radius.circular(10);

    Widget tab(int j) {
      final selected = j == current;
      final error = _triedSubmit && _tabHasMissing(tabs[j]);
      return Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Align(
          alignment: Alignment.topCenter,
          child: Material(
            color: selected ? AppColors.navyMid : const Color(0xFFEFF2F7),
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.vertical(top: radius),
              side: BorderSide(
                color: selected ? AppColors.navyMid : const Color(0xFFE2E8F0),
              ),
            ),
            child: InkWell(
              borderRadius: const BorderRadius.vertical(top: radius),
              onTap: () => _goTo(j),
              child: Container(
                height: _tabHeight,
                padding: EdgeInsets.symmetric(horizontal: isDesktop ? 16 : 12),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tabs[j].title,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                        color:
                            selected ? Colors.white : const Color(0xFF64748B),
                      ),
                    ),
                    if (error) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.error_rounded,
                          size: 15,
                          color: selected ? Colors.white : AppColors.dangerRed),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget arrow(IconData icon, VoidCallback? onTap) => Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Material(
            color: Colors.white,
            shape: CircleBorder(
              side: BorderSide(
                color: onTap == null
                    ? const Color(0xFFE2E8F0)
                    : AppColors.lightBorder,
              ),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 28,
                height: 28,
                child: Icon(
                  icon,
                  size: 20,
                  color: onTap == null
                      ? const Color(0xFFCBD5E1)
                      : AppColors.navyMid,
                ),
              ),
            ),
          ),
        );

    final panel = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _tabHeight,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [for (var j = 0; j < tabs.length; j++) tab(j)],
            ),
          ),
        ),
        // Only as tall as the open tab; a long one scrolls inside
        Flexible(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppColors.lightBorder),
              borderRadius: const BorderRadius.only(
                topRight: radius,
                bottomLeft: radius,
                bottomRight: radius,
              ),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
              child: _tabBody(tabs[current], provider),
            ),
          ),
        ),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: _arrowGutter,
          child: current > 0
              ? Align(
                  alignment: Alignment.topLeft,
                  child: arrow(
                      Icons.chevron_left_rounded, () => _goTo(current - 1)),
                )
              : const SizedBox.shrink(),
        ),
        Expanded(child: panel),
        SizedBox(
          width: _arrowGutter,
          child: Align(
            alignment: Alignment.topRight,
            child: arrow(Icons.chevron_right_rounded,
                current < tabs.length - 1 ? () => _goTo(current + 1) : null),
          ),
        ),
      ],
    );
  }

  /// The open tab's sections, one after another
  Widget _tabBody(
      ({String title, List<Map> sections}) tab, MuddemalProvider provider) {
    final children = <Widget>[];
    for (final section in tab.sections) {
      final isCategory = section['kind'] == 'category_fields';
      final fields = _shownFields(section) ?? const <_FieldSpec>[];
      final widgetList = _widgetList(section);
      if (widgetList != null) {
        // The case form's own list and widget, as on the Theft form:
        // items grouped by type, "Add ... — select type", recovery
        final group = widgetList.first;
        final missing = _triedSubmit && _widgetListMissing(section, widgetList);
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              DynamicRepeatingGroupWidget(
                key: ValueKey('widget_list_${group.fieldKey}'),
                fieldDef: group,
                childFields: widgetList.skip(1).toList(),
                // The very list it last reported: a new copy on every build
                // would make it start its rows over
                value: _values[group.fieldKey],
                formValues: _values,
                onChanged: (rows) =>
                    setState(() => _values[group.fieldKey] = rows),
              ),
              if (missing)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Text(
                    _text('required_message').isEmpty
                        ? '${group.fieldLabel} is required'
                        : _text('required_message')
                            .replaceAll('{label}', group.fieldLabel),
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: AppColors.dangerRed),
                  ),
                ),
            ],
          ),
        ));
        children.addAll(_rows(fields));
      } else if (isCategory && provider.isFieldsLoading) {
        children.add(const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Center(child: CircularProgressIndicator()),
        ));
      } else if (isCategory && _formList.isNotEmpty) {
        // The case form's own list and widget (e.g. the Theft form's stolen
        // property), one item per Muddemal property
        final group = _formList.first;
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: DynamicRepeatingGroupWidget(
            key: ValueKey('form_list_${group.fieldKey}'),
            fieldDef: group,
            childFields: _formList.skip(1).toList(),
            // The very list it last reported: a new copy on every build
            // would make it start its rows over
            value: _values[group.fieldKey],
            maxItems: 1,
            formValues: _values,
            onChanged: _onFormListChanged,
          ),
        ));
        // The type's own fields as well (Identification Marks, ...)
        children.addAll(_rows(fields));
      } else if (isCategory && fields.isEmpty) {
        children.add(_note(_message('category_fields_empty')));
      } else {
        children.addAll(_rows(fields));
      }
    }
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  /// Fields with the same row number side by side, the rest one per line.
  List<Widget> _rows(List<_FieldSpec> fields) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final out = <Widget>[];
    var i = 0;
    while (i < fields.length) {
      final row = fields[i].row;
      final group = <_FieldSpec>[fields[i++]];
      while (row != null && i < fields.length && fields[i].row == row) {
        group.add(fields[i++]);
      }
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: group.length == 1 || narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < group.length; j++) ...[
                    if (j > 0) const SizedBox(height: 16),
                    _field(group[j]),
                  ],
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var j = 0; j < group.length; j++) ...[
                    if (j > 0) const SizedBox(width: 16),
                    Expanded(flex: group[j].flex, child: _field(group[j])),
                  ],
                ],
              ),
      ));
    }
    return out;
  }

  String? Function(dynamic)? _validator(_FieldSpec f) {
    if (!f.required) return null;
    final template = _text('required_message');
    final message =
        template.isEmpty ? f.label : template.replaceAll('{label}', f.label);
    return (v) => (v == null || '$v'.trim().isEmpty) ? message : null;
  }

  /// The label above the box, as in the common case form
  Widget _labelled(_FieldSpec f, Widget input) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text.rich(
            TextSpan(
              text: f.label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.navyDark,
              ),
              children: [
                if (f.required)
                  const TextSpan(
                    text: ' *',
                    style: TextStyle(
                      color: AppColors.dangerRed,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
            ),
          ),
        ),
        input,
      ],
    );
  }

  Widget _field(_FieldSpec f) {
    final provider = context.read<MuddemalProvider>();

    switch (f.type) {
      case 'register':
        // Long lists: always picked with a search box. The officer's name
        // also matches, though only CR, register and station are shown.
        final registers = _visibleRegisters(provider);
        return _labelled(
          f,
          _searchablePicker<int>(
            f,
            {
              for (final r in registers)
                r.id:
                    '${r.crNumberSnapshot} (${r.registerNo}) - ${r.stationName}'
            },
            alsoMatches: {for (final r in registers) r.id: r.ioName ?? ''},
          ),
        );
      case 'category':
        final categories = {
          for (final c in provider.categories) c.categoryCode: c.categoryName
        };
        return _labelled(
          f,
          f.searchable
              ? _searchablePicker<String>(f, categories)
              : _dropdown<String>(f, categories),
        );
      case 'dropdown':
        final options = _options(f);
        final current = _values[f.key]?.toString();
        if (current != null && current.isNotEmpty) {
          options.putIfAbsent(current, () => current); // keep an old value
        }
        return _labelled(
          f,
          f.searchable
              ? _searchablePicker<String>(f, options)
              : _dropdown<String>(f, options),
        );
      case 'picker':
        // The Theft form's picker for this type (notes, animals, wires...):
        // its choices, and Other, which opens a box to type any value
        final value = '${_values[f.key] ?? ''}'.trim();
        final isOther = f.pickerOther &&
            (_pickerOther.contains(f.key) ||
                (value.isNotEmpty && !f.options.contains(value)));
        final choices = {
          for (final o in f.options) o: o,
          if (f.pickerOther)
            _otherChoice: f.pickerOtherLabel ?? _t('Other (type)'),
        };
        if (!f.pickerOther && value.isNotEmpty) {
          choices.putIfAbsent(value, () => value); // keep an old value
        }
        final ctrl = _controllers.putIfAbsent(f.key, TextEditingController.new);
        return _labelled(
          f,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                key: ValueKey('picker_${f.key}_${_listType(f.listKey ?? '')}'),
                value: isOther
                    ? _otherChoice
                    : (choices.containsKey(value) ? value : null),
                isExpanded: true,
                decoration: _decoration(hint: 'Select ${f.label}'),
                style: GoogleFonts.poppins(
                    fontSize: 13, color: AppColors.lightText),
                items: [
                  for (final o in choices.entries)
                    DropdownMenuItem(
                      value: o.key,
                      child: Text(o.value, overflow: TextOverflow.ellipsis),
                    ),
                ],
                validator: _validator(f),
                onChanged: (v) {
                  if (v == _otherChoice) {
                    _pickerOther.add(f.key);
                    _setValue(f, '');
                    _onChanged(f, '');
                  } else {
                    _pickerOther.remove(f.key);
                    _setValue(f, v);
                    _onChanged(f, v);
                  }
                },
              ),
              if (isOther) ...[
                const SizedBox(height: 8),
                TextFormField(
                  controller: ctrl,
                  style: GoogleFonts.poppins(
                      fontSize: 13, color: AppColors.lightText),
                  decoration: _decoration(hint: f.hint ?? 'Type ${f.label}'),
                  onChanged: (v) => _onChanged(f, v),
                ),
              ],
            ],
          ),
        );
      case 'checkbox':
        return InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () => _onChanged(f, _values[f.key] != true),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.lightBorder),
            ),
            child: Row(children: [
              Checkbox(
                value: _values[f.key] == true,
                activeColor: AppColors.navyMid,
                onChanged: (v) => _onChanged(f, v ?? false),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(f.label,
                    style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navyDark)),
              ),
            ]),
          ),
        );
      case 'date':
        final ctrl = _controllers.putIfAbsent(f.key, TextEditingController.new);
        return _labelled(
          f,
          TextFormField(
            controller: ctrl,
            readOnly: true, // the picker keeps the date in one format
            style:
                GoogleFonts.poppins(fontSize: 13, color: AppColors.lightText),
            decoration: _decoration(
              hint: f.hint ?? 'YYYY-MM-DD',
              suffixIcon: const Icon(Icons.calendar_month_rounded,
                  size: 18, color: AppColors.navyMid),
            ),
            validator: _validator(f),
            onTap: () async {
              final dt = await showDatePicker(
                context: context,
                initialDate: DateTime.tryParse(ctrl.text) ?? DateTime.now(),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (dt != null) {
                ctrl.text = DateFormat('yyyy-MM-dd').format(dt);
                _onChanged(f, ctrl.text);
              }
            },
          ),
        );
      default:
        final ctrl = _controllers.putIfAbsent(f.key, TextEditingController.new);
        final numeric = f.type == 'number' || f.type == 'decimal';
        return _labelled(
          f,
          TextFormField(
            controller: ctrl,
            maxLines: f.type == 'textarea' ? 3 : 1,
            keyboardType: numeric ? TextInputType.number : TextInputType.text,
            style:
                GoogleFonts.poppins(fontSize: 13, color: AppColors.lightText),
            decoration: _decoration(hint: f.hint ?? 'Enter ${f.label}'),
            validator: _validator(f),
            onChanged: (v) => _onChanged(f, v),
          ),
        );
    }
  }

  Widget _dropdown<T>(_FieldSpec f, Map<T, String> options) {
    final value = _values[f.key];
    return DropdownButtonFormField<T>(
      value: options.containsKey(value) ? value as T : null,
      isExpanded: true,
      decoration: _decoration(hint: f.hint ?? 'Select ${f.label}'),
      style: GoogleFonts.poppins(fontSize: 13, color: AppColors.lightText),
      items: [
        for (final o in options.entries)
          DropdownMenuItem<T>(
            value: o.key,
            child: Text(o.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      validator: _validator(f),
      onChanged: (v) => _onChanged(f, v),
    );
  }

  /// A field that opens a list with a search box; [alsoMatches] adds hidden
  /// text an option can be found by.
  Widget _searchablePicker<T>(
    _FieldSpec f,
    Map<T, String> options, {
    Map<T, String> alsoMatches = const {},
  }) {
    final value = _values[f.key];
    final selected = options.containsKey(value) ? value as T : null;
    return FormField<T>(
      key: ValueKey('${f.key}-$selected'),
      initialValue: selected,
      validator: _validator(f),
      builder: (state) => InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () async {
          final picked = await showDialog<T>(
            context: context,
            builder: (_) => _SearchDialog<T>(
              title: f.label,
              hint: f.hint ?? f.label,
              options: options,
              alsoMatches: alsoMatches,
              selected: selected,
            ),
          );
          if (picked != null) {
            state.didChange(picked);
            _onChanged(f, picked);
          }
        },
        child: InputDecorator(
          isEmpty: selected == null,
          decoration: _decoration(
            hint: f.hint ?? 'Search ${f.label}',
            suffixIcon: const Icon(Icons.search_rounded,
                size: 18, color: AppColors.navyMid),
          ).copyWith(errorText: state.errorText),
          child: Text(
            selected == null ? '' : options[selected]!,
            overflow: TextOverflow.ellipsis,
            style:
                GoogleFonts.poppins(fontSize: 13, color: AppColors.lightText),
          ),
        ),
      ),
    );
  }

  /// The common case form's bottom bar: Previous, Section x of y, Submit
  /// (filled on the last tab), Next.
  Widget _footer(int total, int current) {
    final w = MediaQuery.sizeOf(context).width;
    final isDesktop = w >= 1000;
    final isPhone = w < 600;
    final isLast = current == total - 1;
    final done = current + 1;

    final btnShape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md));
    final btnPad = EdgeInsets.symmetric(
        horizontal: isPhone ? 6 : 18, vertical: isPhone ? 8 : 13);
    final btnText = GoogleFonts.poppins(
        fontSize: isPhone ? 12 : 13, fontWeight: FontWeight.w600);
    final minSize = isPhone ? const Size(0, 38) : const Size(64, 44);
    final tapSize = isPhone ? MaterialTapTargetSize.shrinkWrap : null;

    Widget label(List<Widget> parts) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: parts,
        );
    Widget fit(String text) => Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(text, style: btnText),
          ),
        );

    final prevBtn = current == 0
        ? null
        : OutlinedButton(
            onPressed: () => _goTo(current - 1),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.navyDark,
              side: const BorderSide(color: AppColors.lightBorder),
              shape: btnShape,
              padding: btnPad,
              minimumSize: minSize,
              tapTargetSize: tapSize,
            ),
            child: label([
              Icon(Icons.arrow_back_rounded, size: isPhone ? 15 : 16),
              SizedBox(width: isPhone ? 4 : 8),
              fit(_navText('previous', 'Previous')),
            ]),
          );

    final nextBtn = isLast
        ? null
        : ElevatedButton(
            onPressed: () => _goTo(current + 1),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navyMid,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: btnShape,
              padding: btnPad,
              minimumSize: minSize,
              tapTargetSize: tapSize,
            ),
            child: label([
              fit(_navText('next', 'Next')),
              SizedBox(width: isPhone ? 4 : 8),
              Icon(Icons.arrow_forward_rounded, size: isPhone ? 15 : 16),
            ]),
          );

    final submitChild = label([
      _isSubmitting
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(Icons.check_circle_outline_rounded, size: isPhone ? 15 : 16),
      SizedBox(width: isPhone ? 4 : 8),
      fit(_text(_editing ? 'submit_edit' : 'submit_add')),
    ]);
    final onSubmit = _isSubmitting ? null : _onSubmitPressed;
    final Widget submitBtn = isLast
        ? ElevatedButton(
            onPressed: onSubmit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navyMid,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: btnShape,
              padding: btnPad,
              minimumSize: minSize,
              tapTargetSize: tapSize,
            ),
            child: submitChild,
          )
        : OutlinedButton(
            onPressed: onSubmit,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.navyMid,
              side: const BorderSide(color: AppColors.navyMid),
              shape: btnShape,
              padding: btnPad,
              minimumSize: minSize,
              tapTargetSize: tapSize,
            ),
            child: submitChild,
          );

    final progress = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _navText('section_progress', 'Section {done} of {total}')
              .replaceAll('{done}', '$done')
              .replaceAll('{total}', '$total'),
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.navyDark,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: isDesktop ? 180 : 120,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: done / total,
              minHeight: 5,
              backgroundColor: const Color(0xFFE2E8F0),
              color: AppColors.navyMid,
            ),
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.lightBorder)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _arrowGutter + 4),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      // Only as tall as the button: the bar must not fill
                      // the screen
                      heightFactor: 1,
                      alignment: Alignment.centerLeft,
                      child: prevBtn ?? const SizedBox.shrink(),
                    ),
                  ),
                  if (!isPhone) progress,
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Flexible(child: submitBtn),
                        if (nextBtn != null) ...[
                          const SizedBox(width: 10),
                          Flexible(child: nextBtn),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _note(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.amber.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text,
          style:
              GoogleFonts.poppins(fontSize: 12, color: AppColors.lightSubText)),
    );
  }

  /// The common case form's box: no floating label, white, rounded
  InputDecoration _decoration({String? hint, Widget? suffixIcon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle:
          GoogleFonts.poppins(fontSize: 12, color: AppColors.lightSubText),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      filled: true,
      fillColor: Colors.white,
      suffixIcon: suffixIcon,
      suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.lightBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.lightBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.navyMid, width: 1.5),
      ),
    );
  }
}

/// A list of choices with a search box above it; returns the picked value.
class _SearchDialog<T> extends StatefulWidget {
  final String title;
  final String hint;
  final Map<T, String> options;
  final Map<T, String> alsoMatches;
  final T? selected;

  const _SearchDialog({
    super.key,
    required this.title,
    required this.hint,
    required this.options,
    required this.alsoMatches,
    required this.selected,
  });

  @override
  State<_SearchDialog<T>> createState() => _SearchDialogState<T>();
}

class _SearchDialogState<T> extends State<_SearchDialog<T>> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Every word typed must appear somewhere in the option or its hidden text
  List<MapEntry<T, String>> get _matches {
    final words = _search.text.toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    return widget.options.entries.where((o) {
      final text =
          '${o.value} ${widget.alsoMatches[o.key] ?? ''}'.toLowerCase();
      return words.every(text.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
              child: Row(children: [
                Expanded(
                  child: Text(widget.title,
                      style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navyDark)),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: TextField(
                controller: _search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                // Enter picks the only match
                onSubmitted: (_) {
                  if (matches.length == 1) {
                    Navigator.pop(context, matches.first.key);
                  }
                },
                style: GoogleFonts.poppins(fontSize: 14),
                decoration: InputDecoration(
                  hintText: widget.hint,
                  prefixIcon: const Icon(Icons.search_rounded,
                      size: 20, color: AppColors.navyMid),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () => setState(_search.clear),
                        ),
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: AppColors.lightBorder),
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: matches.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Icon(Icons.search_off_rounded,
                          size: 36, color: AppColors.lightSubText),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: matches.length,
                      itemBuilder: (context, i) {
                        final o = matches[i];
                        final isSelected = o.key == widget.selected;
                        return ListTile(
                          dense: true,
                          selected: isSelected,
                          selectedTileColor:
                              AppColors.navyMid.withOpacity(0.06),
                          title: Text(o.value,
                              style: GoogleFonts.poppins(
                                  fontSize: 13.5,
                                  color: AppColors.navyDark,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.w400)),
                          trailing: isSelected
                              ? const Icon(Icons.check_circle_rounded,
                                  size: 18, color: AppColors.successGreen)
                              : null,
                          onTap: () => Navigator.pop(context, o.key),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
