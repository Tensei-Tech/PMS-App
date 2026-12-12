import 'dart:async';
import 'package:flutter/foundation.dart';

import 'api_config.dart';
import 'api_service.dart';

/// Database-driven configuration service for the Preventive & Istegasha module.
/// Loads dynamic dropdown options (OptionValue), defaults, section titles, and
/// statutory messages from PostgreSQL via `/api/preventive/config/`.
class PreventiveService {
  static final PreventiveService _instance = PreventiveService._internal();
  factory PreventiveService() => _instance;
  PreventiveService._internal();

  final ApiService _api = ApiService();
  Map<String, dynamic>? _cachedConfig;

  void clearConfigCache() {
    _cachedConfig = null;
  }

  Future<Map<String, dynamic>> fetchConfig({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedConfig != null && _cachedConfig!.isNotEmpty) {
      return _cachedConfig!;
    }
    try {
      final response = await _api.get(ApiConfig.preventiveConfig);
      if (response.isSuccess && response.data is Map) {
        _cachedConfig = Map<String, dynamic>.from(response.data as Map);
        return _cachedConfig!;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PreventiveService] fetchConfig error: $e');
      }
    }
    return _cachedConfig ?? {};
  }

  @visibleForTesting
  void seedConfigForTesting(Map<String, dynamic> config) {
    _cachedConfig = Map<String, dynamic>.from(config);
  }

  List<String> get caseStatuses {
    final list = _cachedConfig?['case_statuses'];
    if (list is List && list.isNotEmpty) {
      return list.map((e) => e.toString()).toList();
    }
    return const [];
  }

  List<String> get riskFlags {
    final list = _cachedConfig?['risk_flags'];
    if (list is List && list.isNotEmpty) {
      return list.map((e) => e.toString()).toList();
    }
    return const [];
  }

  List<String> get actionStatuses {
    final list = _cachedConfig?['action_statuses'];
    if (list is List && list.isNotEmpty) {
      return list.map((e) => e.toString()).toList();
    }
    return const [];
  }

  List<String> get accusedActionTypes {
    final list = _cachedConfig?['accused_action_types'];
    if (list is List && list.isNotEmpty) {
      return list.map((e) => e.toString()).toList();
    }
    return const [];
  }

  List<String> get yesNoOptions {
    final list = _cachedConfig?['yes_no_options'];
    if (list is List && list.isNotEmpty) {
      return list.map((e) => e.toString()).toList();
    }
    return const [];
  }

  Map<String, dynamic> get defaults {
    final m = _cachedConfig?['defaults'];
    if (m is Map) {
      return Map<String, dynamic>.from(m);
    }
    return const {};
  }

  Map<String, String> get sectionTitles {
    final m = _cachedConfig?['section_titles'];
    if (m is Map) {
      return m.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return const {};
  }

  Map<String, String> get actionLabels {
    final m = _cachedConfig?['action_labels'];
    if (m is Map) {
      return m.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return const {};
  }

  Map<String, String> get messages {
    final m = _cachedConfig?['messages'];
    if (m is Map) {
      return m.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return const {};
  }

  String get sectionTitle => _cachedConfig?['section_title']?.toString() ?? '';

  // ── Texts, labels, hints and values kept in the database ────────────────
  // (module_settings preventive / config). A key the database does not hold
  // gives an empty string: the app holds no texts of its own.

  /// One block of the configuration (texts, card, list, row ...).
  Map<String, dynamic> group(String name) {
    final m = _cachedConfig?[name];
    return m is Map ? Map<String, dynamic>.from(m) : const {};
  }

  /// A text inside a block, e.g. `of('card', 'edit')`.
  String of(String block, String key, [Map<String, String>? args]) =>
      _fill(group(block)[key]?.toString() ?? '', args);

  static String _fill(String text, Map<String, String>? args) {
    var out = text;
    args?.forEach((k, v) => out = out.replaceAll('{$k}', v));
    return out;
  }

  /// A button, message or heading; `{name}` parts are filled from [args].
  String text(String key, [Map<String, String>? args]) =>
      _fill(group('texts')[key]?.toString() ?? '', args);

  /// A field label.
  String label(String key, [Map<String, String>? args]) =>
      _fill(group('labels')[key]?.toString() ?? '', args);

  /// A field's hint (placeholder).
  String hint(String key, [Map<String, String>? args]) =>
      _fill(group('hints')[key]?.toString() ?? '', args);

  /// A word the form's logic compares with (yes, no, other ...).
  String value(String key) => group('values')[key]?.toString() ?? '';

  /// A card title; the Marathi one is [sectionMarathiTitle].
  String cardTitle(String key) => sectionTitles[key] ?? '';

  String sectionMarathiTitle(String key) =>
      group('section_titles_marathi')[key]?.toString() ?? '';

  /// 'danger' / 'warning' / 'success' for an option the database marks, else null.
  String? tone(String option) => group('tones')[option]?.toString();

  /// Template fields the form draws itself (not repeated under Additional Information).
  Set<String> get knownFieldKeys {
    final list = _cachedConfig?['known_field_keys'];
    return list is List
        ? list.map((e) => e.toString().toLowerCase()).toSet()
        : <String>{};
  }

  /// Columns of the Preventive list card the database leaves out (e.g. investigating_officer).
  Set<String> get listHiddenColumns {
    final list = _cachedConfig?['list_hidden_columns'];
    return list is List ? list.map((e) => e.toString()).toSet() : <String>{};
  }

  /// The section of the case form that the list's Edit opens (and the only one it
  /// lets the officer change), e.g. 'Preventive Action'; empty = the whole form.
  String get editFocusSection =>
      _cachedConfig?['edit_focus_section']?.toString() ?? '';

  // ── Extra tabs of the list (My Cases / All Cases / Other Preventive) ───────
  // The tabs, their labels and the cases each holds come from the backend
  // (module_settings preventive / list_tabs).
  // The raw answer is kept (static: the service is a singleton, and a hot reload
  // keeps the old instance); the typed list is built from it each time.
  static List<Map<String, dynamic>> _rawListTabs = const [];

  List<({String key, String label, String icon, Set<String> ids})>
      get listTabs => [
            for (final t in _rawListTabs)
              (
                key: t['key']?.toString() ?? '',
                label: t['label']?.toString() ?? '',
                icon: t['icon']?.toString() ?? '',
                ids: {
                  for (final id in (t['case_ids'] as List? ?? const []))
                    id.toString()
                },
              ),
          ];

  /// Whether the tab [key] shows the Add Case button (database flag allow_add).
  bool listTabAllowsAdd(String? key) => _rawListTabs
      .any((t) => t['key']?.toString() == key && t['allow_add'] == true);

  Future<void> loadListTabs() async {
    try {
      final res = await _api.get(ApiConfig.preventiveListTabs);
      final raw =
          res.isSuccess && res.data is Map ? (res.data as Map)['tabs'] : null;
      if (raw is List) {
        _rawListTabs = [
          for (final t in raw.whereType<Map>()) Map<String, dynamic>.from(t)
        ];
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[PreventiveService] loadListTabs: $e');
    }
  }

  // ── Case status from the accused (done / in progress / pending) ───────────
  // Worked out by the backend (module_settings preventive / status_config).
  static final Map<String, Map<String, dynamic>> _statuses = {};

  /// Ask the backend for the status of these cases.
  Future<void> loadStatuses(List<String> caseIds) async {
    if (caseIds.isEmpty) return;
    try {
      final res =
          await _api.post(ApiConfig.preventiveStatuses, data: {'ids': caseIds});
      final map = res.isSuccess && res.data is Map
          ? (res.data as Map)['statuses']
          : null;
      if (map is Map) {
        map.forEach((k, v) {
          if (v is Map) _statuses[k.toString()] = Map<String, dynamic>.from(v);
        });
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[PreventiveService] loadStatuses: $e');
    }
  }

  /// A text of the Summary screen (database: preventive / config -> summary).
  String summaryText(String key) => group('summary')[key]?.toString() ?? '';

  /// The Summary table's columns, in the database's order.
  List<Map<String, dynamic>> get summaryColumns => [
        for (final c in (group('summary')['columns'] as List? ?? const []))
          if (c is Map) Map<String, dynamic>.from(c)
      ];

  /// Whether the case's status is one the database counts as done.
  bool summaryDone(String caseId) =>
      (group('summary')['done_statuses'] as List? ?? const [])
          .contains(_statuses[caseId]?['key']);

  /// The status label of a case (the database's wording), or null while unknown.
  String? statusLabel(String caseId) {
    final label = _statuses[caseId]?['label']?.toString() ?? '';
    return label.isEmpty ? null : label;
  }

  /// The number shown at the status's top right corner (accused still without a
  /// preventive action), or null when the status shows none.
  int? statusBadge(String caseId) {
    final badge = _statuses[caseId]?['badge'];
    return badge is num && badge > 0 ? badge.toInt() : null;
  }

  /// The logged-in officer's unread Preventive reminders (notification screen, bell badge).
  Future<Map<String, dynamic>> fetchReminders() async {
    try {
      final response = await _api.get(ApiConfig.preventiveReminders);
      if (response.isSuccess && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[PreventiveService] fetchReminders: $e');
    }
    return {'count': 0, 'results': []};
  }

  /// Mark the officer's Preventive reminders as read.
  Future<void> markRemindersSeen() async {
    try {
      await _api.post(ApiConfig.preventiveRemindersSeen);
    } catch (e) {
      if (kDebugMode) debugPrint('[PreventiveService] markRemindersSeen: $e');
    }
  }

  /// The list's Remind button: tell the case's Investigating Officer now. The
  /// answer's message (or error) is the backend's own text from the database.
  Future<ApiResponse> sendReminder(String caseId) async {
    try {
      return await _api.post(ApiConfig.preventiveRemind(caseId));
    } catch (e) {
      return ApiResponse.error('Exception: $e');
    }
  }

  /// The key the form document is saved under in a case's extra_fields.
  String get formKey => _cachedConfig?['form_key']?.toString() ?? '';
}
