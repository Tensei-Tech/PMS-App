import 'package:intl/intl.dart';

import '../modules/core/models/base_record.dart';
import '../modules/preventive/screens/preventive_form_screen.dart';
import '../services/preventive_service.dart';

/// The values one Preventive case shows, used by the list card and the summary.
/// Which answers hold each value comes from the database
/// (module_settings preventive / config -> row).
Map<String, String> preventiveRowValues(ModuleRecord record) {
  final service = PreventiveService();
  final config = service.group('row');
  final dash = service.text('empty_value');

  final extra = Map<String, dynamic>.from(record.extraFields);
  final prevMap = extra[kPreventiveFormExtraFieldsKey] is Map
      ? Map<String, dynamic>.from(extra[kPreventiveFormExtraFieldsKey] as Map)
      : extra;

  Map<String, dynamic> child(String key) => prevMap[key] is Map
      ? Map<String, dynamic>.from(prevMap[key] as Map)
      : <String, dynamic>{};
  final sections = child('sections');
  final accusedList = prevMap['accusedList'] is List
      ? (prevMap['accusedList'] as List)
      : <dynamic>[];

  final scopes = <String, Map>{
    'case': child('caseRef'),
    'form': prevMap,
    'istegasha': child('istegasha'),
    'sections': sections,
    'extra': extra,
    'record': {
      'caseNumber': record.caseNumber,
      'subCategory': record.subCategory,
      'assignedOfficer': record.assignedOfficer,
    },
  };

  List<String> keys(dynamic list) =>
      list is List ? [for (final k in list) k.toString()] : const [];

  /// The value at a path such as `extra.commonForm.acts_sections`.
  dynamic at(String path) {
    final parts = path.split('.');
    dynamic value = scopes[parts.first];
    for (final part in parts.skip(1)) {
      value = value is Map ? value[part] : null;
    }
    return value;
  }

  /// The first answer present under the database's paths for [name].
  dynamic first(String name) {
    for (final path in keys(config[name])) {
      final value = at(path);
      if (value != null) return value;
    }
    return null;
  }

  String trimmed(dynamic value) => value?.toString().trim() ?? '';

  /// The first filled answer under the database's paths for [name].
  String filled(String name) {
    for (final path in keys(config[name])) {
      final value = trimmed(at(path));
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  /// The first value of a list entry under the database's keys for [name].
  dynamic ofItem(Map item, dynamic names) {
    for (final key in keys(names)) {
      if (item[key] != null) return item[key];
    }
    return null;
  }

  final actionLists = [
    for (final l in (config['action_lists'] as List? ?? const []))
      if (l is Map) l
  ];

  /// The first entry of an action list, or null.
  Map? firstAction(Map list) {
    final value = at(list['list']?.toString() ?? '');
    return value is List && value.isNotEmpty && value.first is Map
        ? value.first as Map
        : null;
  }

  // 1. SR. CR. No.
  String crNo = trimmed(first('cr_no'));
  if (crNo.isEmpty) crNo = record.id;

  // 2. Crime Category (the module's own name is not a category)
  final generic = config['generic_category']?.toString().toLowerCase() ?? '';
  bool real(String value) => value.isNotEmpty && value.toLowerCase() != generic;
  String categoryLabel = trimmed(first('category'));
  if (!real(categoryLabel)) {
    final sub = record.subCategory?.trim() ?? '';
    final display = record.firestoreCategoryDisplayName;
    final fallback = trimmed(first('category_fallback'));
    categoryLabel = real(sub)
        ? sub
        : real(display)
            ? display
            : real(fallback)
                ? fallback
                : '';
  }

  // 3. Sec. Act
  final selected = first('selected_sections');
  final secList =
      selected is List ? selected.join(', ') : (selected?.toString() ?? '');
  final act = trimmed(first('act'));
  final otherSections = filled('other_sections');
  String sectionAct;
  if (secList.isNotEmpty && act.isNotEmpty) {
    sectionAct = '$secList $act';
  } else if (secList.isNotEmpty) {
    sectionAct = secList;
  } else if (act.isNotEmpty) {
    sectionAct = act;
  } else if (record.description.trim().isNotEmpty) {
    sectionAct = record.description.trim();
  } else if (filled('ipc_sections').isNotEmpty) {
    sectionAct = '$secList $act';
  } else if (otherSections.isNotEmpty) {
    sectionAct = otherSections;
  } else {
    sectionAct = dash;
  }

  String sectionOf(Map item) => trimmed(ofItem(item, config['item_section']));
  String actOf(Map item) => trimmed(ofItem(item, config['item_act']));
  bool noSection() => sectionAct.isEmpty || sectionAct == dash;

  if (noSection()) {
    final charges = first('charges');
    final parts = <String>[];
    if (charges is List) {
      for (final item in charges) {
        if (item is Map) {
          final a = actOf(item);
          final s = sectionOf(item);
          if (s.isNotEmpty) parts.add(a.isNotEmpty ? '$s $a' : s);
        } else if (item is String && item.trim().isNotEmpty) {
          parts.add(item.trim());
        }
      }
    } else if (charges is Map) {
      for (final val in charges.values) {
        if (val is Map) {
          final a = actOf(val);
          final s = val['sections'];
          if (s is List && s.isNotEmpty) {
            parts.add('$a ${s.join(', ')}');
          } else if (s != null && s.toString().trim().isNotEmpty) {
            parts.add('$a $s');
          }
        }
      }
    }
    if (parts.isNotEmpty) sectionAct = parts.join(', ');
  }
  if (noSection()) {
    final raw = first('acts_sections');
    if (raw is List) {
      final parts = <String>[];
      for (final item in raw) {
        if (item is Map) {
          final a = actOf(item);
          final s = sectionOf(item);
          if (s.isNotEmpty) {
            parts.add(a.isNotEmpty ? '$s $a' : s);
          } else if (a.isNotEmpty) {
            parts.add(a);
          }
        } else if (item is String && item.trim().isNotEmpty) {
          parts.add(item.trim());
        }
      }
      if (parts.isNotEmpty) sectionAct = parts.join(', ');
    }
  }

  // 4. Accused Name
  String accusedName = record.accused.trim();
  if (accusedName.isEmpty) {
    accusedName = trimmed(first('accused_name'));
    if (accusedName.isEmpty) {
      accusedName = accusedList
          .map((a) => a is Map
              ? (ofItem(a, config['accused_item_name'])?.toString() ?? '')
              : a.toString())
          .where((n) => n.trim().isNotEmpty)
          .join(', ');
    }
  }
  if (accusedName.isEmpty) accusedName = dash;

  // 5. Arrest Date
  String arrestDate = trimmed(first('arrest_date'));
  if (arrestDate.isEmpty &&
      accusedList.isNotEmpty &&
      accusedList.first is Map) {
    arrestDate = trimmed(
        ofItem(accusedList.first as Map, config['accused_item_arrest_date']));
  }
  if (arrestDate.isEmpty) arrestDate = filled('arrest_date_extra');
  final dateFormat = config['date_format']?.toString() ?? '';
  if (arrestDate.isEmpty && dateFormat.isNotEmpty) {
    arrestDate = DateFormat(dateFormat).format(record.incidentDate);
  }

  // 6. Preventive Sec. Act
  dynamic prevAct = first('preventive_section_act');
  for (final list in actionLists) {
    if (trimmed(prevAct).isNotEmpty) break;
    final entry = firstAction(list);
    if (entry != null) prevAct = ofItem(entry, list['action']);
  }
  String prevSecAct = trimmed(prevAct);
  if (prevSecAct.isEmpty) prevSecAct = dash;

  // 7. Preventive No.
  String prevNo = trimmed(first('preventive_no'));
  for (final list in actionLists) {
    if (prevNo.isNotEmpty) break;
    final entry = firstAction(list);
    if (entry != null) prevNo = trimmed(ofItem(entry, list['number']));
  }
  if (prevNo.isEmpty) prevNo = dash;

  // 8. IO Name
  String ioName = trimmed(first('io_name'));
  if (ioName.isEmpty) ioName = dash;

  return {
    'cr_no': crNo,
    'category': categoryLabel,
    'section_act': sectionAct,
    'accused_name': accusedName,
    'arrest_date': arrestDate,
    'preventive_section_act': prevSecAct,
    'preventive_no': prevNo,
    'io_name': ioName,
  };
}
