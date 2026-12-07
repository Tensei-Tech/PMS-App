import 'package:intl/intl.dart';

import '../modules/core/models/base_record.dart';
import '../modules/preventive/screens/preventive_form_screen.dart';

/// The values one Preventive case shows, used by the list card and the summary.
Map<String, String> preventiveRowValues(ModuleRecord record) {
  final extra = Map<String, dynamic>.from(record.extraFields);
  final prevMap = extra[kPreventiveFormExtraFieldsKey] is Map
      ? Map<String, dynamic>.from(extra[kPreventiveFormExtraFieldsKey] as Map)
      : extra;

  final caseRef = prevMap['caseRef'] is Map
      ? Map<String, dynamic>.from(prevMap['caseRef'] as Map)
      : <String, dynamic>{};
  final sections = prevMap['sections'] is Map
      ? Map<String, dynamic>.from(prevMap['sections'] as Map)
      : <String, dynamic>{};
  final accusedList = prevMap['accusedList'] is List
      ? (prevMap['accusedList'] as List)
      : <dynamic>[];
  final istegasha = prevMap['istegasha'] is Map
      ? Map<String, dynamic>.from(prevMap['istegasha'] as Map)
      : <String, dynamic>{};

  // 1. SR. CR. No.
  String crNo = (caseRef['crimeNo'] ?? prevMap['crimeNo'] ?? record.caseNumber)
      .toString()
      .trim();
  if (crNo.isEmpty) crNo = record.id;

  // 2. Crime Category
  String categoryLabel = (caseRef['crimeCategory'] ??
          caseRef['category'] ??
          prevMap['crimeCategory'] ??
          prevMap['category'] ??
          record.subCategory ??
          record.extraFields['crimeCategory'] ??
          record.extraFields['category'] ??
          '')
      .toString()
      .trim();
  if (categoryLabel.isEmpty || categoryLabel.toLowerCase() == 'preventive') {
    if (record.subCategory != null &&
        record.subCategory!.trim().isNotEmpty &&
        record.subCategory!.trim().toLowerCase() != 'preventive') {
      categoryLabel = record.subCategory!.trim();
    } else if (record.firestoreCategoryDisplayName.isNotEmpty &&
        record.firestoreCategoryDisplayName.toLowerCase() != 'preventive') {
      categoryLabel = record.firestoreCategoryDisplayName;
    } else {
      final fallback = (record.extraFields['crimeCategory'] ??
              record.extraFields['category'] ??
              '')
          .toString()
          .trim();
      if (fallback.isNotEmpty && fallback.toLowerCase() != 'preventive') {
        categoryLabel = fallback;
      } else {
        categoryLabel = '';
      }
    }
  }

  // 3. Sec. Act
  String sectionAct = '';
  final secList = sections['selectedSections'] is List
      ? (sections['selectedSections'] as List).join(', ')
      : (sections['selectedSections']?.toString() ?? '');
  final act = (sections['act'] ?? prevMap['act'] ?? '').toString().trim();
  if (secList.isNotEmpty && act.isNotEmpty) {
    sectionAct = '$secList $act';
  } else if (secList.isNotEmpty) {
    sectionAct = secList;
  } else if (act.isNotEmpty) {
    sectionAct = act;
  } else if (record.description.trim().isNotEmpty) {
    sectionAct = record.description.trim();
  } else if (sections['ipcSections'] != null &&
      sections['ipcSections'].toString().trim().isNotEmpty) {
    sectionAct = '$secList $act';
  } else if (sections['otherSections'] != null &&
      sections['otherSections'].toString().trim().isNotEmpty) {
    sectionAct = sections['otherSections'].toString().trim();
  } else if (prevMap['otherSections'] != null &&
      prevMap['otherSections'].toString().trim().isNotEmpty) {
    sectionAct = prevMap['otherSections'].toString().trim();
  } else {
    sectionAct = '—';
  }
  if (sectionAct.isEmpty || sectionAct == '—') {
    final charges = extra['charges'] ?? prevMap['charges'];
    if (charges is List && charges.isNotEmpty) {
      final secParts = <String>[];
      for (final item in charges) {
        if (item is Map) {
          final a = (item['act'] ?? '').toString().trim();
          final s = (item['section'] ??
                  item['section_number'] ??
                  item['sections'] ??
                  '')
              .toString()
              .trim();
          if (s.isNotEmpty && a.isNotEmpty) {
            secParts.add('$s $a');
          } else if (s.isNotEmpty) {
            secParts.add(s);
          }
        } else if (item is String && item.trim().isNotEmpty) {
          secParts.add(item.trim());
        }
      }
      if (secParts.isNotEmpty) sectionAct = secParts.join(', ');
    } else if (charges is Map && charges.isNotEmpty) {
      final secParts = <String>[];
      for (final val in charges.values) {
        if (val is Map) {
          final a = (val['act'] ?? '').toString().trim();
          final s = val['sections'];
          if (s is List && s.isNotEmpty) {
            secParts.add('$a ${s.join(', ')}');
          } else if (s != null && s.toString().trim().isNotEmpty) {
            secParts.add('$a $s');
          }
        }
      }
      if (secParts.isNotEmpty) sectionAct = secParts.join(', ');
    }
  }
  if (sectionAct.isEmpty || sectionAct == '—') {
    final rawActsSec = extra['acts_sections'] ??
        (extra['commonForm'] is Map
            ? (extra['commonForm'] as Map)['acts_sections']
            : null);
    if (rawActsSec is List && rawActsSec.isNotEmpty) {
      final parts = <String>[];
      for (final item in rawActsSec) {
        if (item is Map) {
          final a = (item['act'] ?? '').toString().trim();
          final s = (item['section'] ??
                  item['section_number'] ??
                  item['sections'] ??
                  '')
              .toString()
              .trim();
          if (s.isNotEmpty && a.isNotEmpty) {
            parts.add('$s $a');
          } else if (s.isNotEmpty) {
            parts.add(s);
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
    final rawAccused = prevMap['accusedNames'] ?? prevMap['accused'];
    if (rawAccused != null && rawAccused.toString().trim().isNotEmpty) {
      accusedName = rawAccused.toString().trim();
    } else if (accusedList.isNotEmpty) {
      final names = accusedList
          .map((a) => a is Map ? (a['name']?.toString() ?? '') : a.toString())
          .where((n) => n.trim().isNotEmpty)
          .toList();
      if (names.isNotEmpty) {
        accusedName = names.join(', ');
      }
    }
  }
  if (accusedName.isEmpty) accusedName = '—';

  // 5. Arrest Date
  String arrestDate = '';
  final regDate = caseRef['regDate'] ?? prevMap['regDate'];
  if (regDate != null && regDate.toString().trim().isNotEmpty) {
    arrestDate = regDate.toString().trim();
  } else if (accusedList.isNotEmpty &&
      accusedList.first is Map &&
      accusedList.first['arrestDate'] != null &&
      accusedList.first['arrestDate'].toString().trim().isNotEmpty) {
    arrestDate = accusedList.first['arrestDate'].toString().trim();
  } else if (extra['arrest_datetime'] != null &&
      extra['arrest_datetime'].toString().trim().isNotEmpty) {
    arrestDate = extra['arrest_datetime'].toString().trim();
  } else if (extra['arrest_date'] != null &&
      extra['arrest_date'].toString().trim().isNotEmpty) {
    arrestDate = extra['arrest_date'].toString().trim();
  } else {
    arrestDate = DateFormat('dd/MM/yyyy').format(record.incidentDate);
  }

  // 6. Preventive Sec. Act
  String prevSecAct = '';
  dynamic prevAct = istegasha['preventiveSectionAct'] ??
      prevMap['preventiveSectionAct'] ??
      extra['preventiveSectionAct'] ??
      extra['preventiveSecAct'] ??
      extra['preventive_action_type'] ??
      extra['preventiveActionType'] ??
      istegasha['act'] ??
      prevMap['preventiveAct'] ??
      prevMap['preventiveSecAct'] ??
      prevMap['act'];

  if ((prevAct == null || prevAct.toString().trim().isEmpty) &&
      extra['preventive_actions'] is List &&
      (extra['preventive_actions'] as List).isNotEmpty) {
    final firstPa = (extra['preventive_actions'] as List).first;
    if (firstPa is Map) {
      prevAct = firstPa['action'] ?? firstPa['action_type'];
    }
  }
  if ((prevAct == null || prevAct.toString().trim().isEmpty) &&
      extra['preventive_action_items'] is List &&
      (extra['preventive_action_items'] as List).isNotEmpty) {
    final firstPa = (extra['preventive_action_items'] as List).first;
    if (firstPa is Map) {
      prevAct = firstPa['action_type'] ?? firstPa['action'];
    }
  }

  if (prevAct != null && prevAct.toString().trim().isNotEmpty) {
    prevSecAct = prevAct.toString().trim();
  } else {
    prevSecAct = '—';
  }

  // 7. Preventive No.
  String prevNo = (istegasha['preventiveNo'] ??
          prevMap['preventiveNo'] ??
          extra['preventiveNo'] ??
          extra['preventive_no'] ??
          extra['preventive_outward_no'] ??
          '')
      .toString()
      .trim();

  if (prevNo.isEmpty &&
      extra['preventive_actions'] is List &&
      (extra['preventive_actions'] as List).isNotEmpty) {
    final firstPa = (extra['preventive_actions'] as List).first;
    if (firstPa is Map) {
      prevNo = (firstPa['preventiveNumber'] ??
              firstPa['preventive_number'] ??
              firstPa['outwardNumber'] ??
              firstPa['outward_number'] ??
              '')
          .toString()
          .trim();
    }
  }
  if (prevNo.isEmpty &&
      extra['preventive_action_items'] is List &&
      (extra['preventive_action_items'] as List).isNotEmpty) {
    final firstPa = (extra['preventive_action_items'] as List).first;
    if (firstPa is Map) {
      prevNo = (firstPa['preventive_number'] ??
              firstPa['preventiveNumber'] ??
              firstPa['outward_number'] ??
              firstPa['outwardNumber'] ??
              '')
          .toString()
          .trim();
    }
  }
  if (prevNo.isEmpty) prevNo = '—';

  // 8. IO Name
  String ioName = (istegasha['ioName'] ??
          prevMap['ioName'] ??
          extra['io_name'] ??
          extra['investigating_officer'] ??
          prevMap['assignedOfficer'] ??
          record.assignedOfficer)
      .toString()
      .trim();
  if (ioName.isEmpty) ioName = '—';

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
