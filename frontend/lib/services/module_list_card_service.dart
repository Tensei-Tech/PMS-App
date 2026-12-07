import 'package:flutter/foundation.dart';

import 'api_config.dart';
import 'api_service.dart';

/// The row-style list card of a module, kept in the database
/// (module_settings <module_key> / list_card, served by /api/list-card/<module_key>/):
/// its columns, action buttons and the placeholder for an empty value. A module
/// without a row there gets no card config and keeps its usual list card.
class ModuleListCardService {
  static final ModuleListCardService _instance =
      ModuleListCardService._internal();
  factory ModuleListCardService() => _instance;
  ModuleListCardService._internal();

  final ApiService _api = ApiService();
  final Map<String, Map<String, dynamic>> _cards = {};

  Future<void> load(String moduleKey, {bool forceRefresh = false}) async {
    if (moduleKey.isEmpty || (!forceRefresh && _cards.containsKey(moduleKey))) {
      return;
    }
    try {
      final res = await _api.get(ApiConfig.listCard(moduleKey));
      if (res.isSuccess && res.data is Map) {
        final card = (res.data as Map)['list_card'];
        _cards[moduleKey] =
            card is Map ? Map<String, dynamic>.from(card) : const {};
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[ModuleListCardService] $moduleKey: $e');
    }
  }

  /// The loaded card config, or null while it is not loaded or the module has none.
  Map<String, dynamic>? configFor(String moduleKey) {
    final card = _cards[moduleKey];
    return (card == null || card.isEmpty) ? null : card;
  }
}
