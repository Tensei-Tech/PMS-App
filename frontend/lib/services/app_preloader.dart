// lib/services/app_preloader.dart
// Loads the dashboard's data while the splash screen plays (and right after
// login), so the dashboard opens with it already there.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../modules/core/models/base_record.dart';
import '../utils/app_data_cache.dart';
import '../utils/category_navigation_helper.dart';
import 'case_service.dart';

/// Who the data is loaded for. Built from the signed-in user.
class PreloadTarget {
  final String uid;
  final String stateCode;
  final String station;

  const PreloadTarget({
    required this.uid,
    required this.stateCode,
    required this.station,
  });

  /// The station value the dashboard asks Recent Cases for.
  String get recentKey => station.trim().isEmpty ? 'ALL' : station.trim();

  String get scope =>
      AppDataCache.scopeFor(uid: uid, stateCode: stateCode, station: station);
}

class AppPreloader {
  AppPreloader._();

  /// Preloaded Recent Cases older than this are not used; the dashboard then
  /// loads them itself.
  static const Duration recentMaxAge = Duration(minutes: 2);

  static String? _scope;
  static String? _recentKey;
  static DateTime? _startedAt;
  static Future<List<ModuleRecord>?>? _recentFuture;
  static List<ModuleRecord>? _recentResult;
  static bool _recentDone = false;

  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  @visibleForTesting
  static Future<List<ModuleRecord>?> Function(String station) fetchRecent =
      (station) => CaseService().fetchRecentCases(station);

  /// Dashboard settings: tiles, tools, categories and category navigation.
  /// Each call keeps its result in the service's own cache.
  @visibleForTesting
  static Future<void> Function() fetchSettings = _fetchSettings;

  static Future<void> _fetchSettings() async {
    await Future.wait<void>([
      CaseService().fetchDashboardTiles(),
      CaseService().fetchDashboardTools(),
      CaseService().fetchAllCategories(),
      CategoryNavigationHelper.warmUp(),
    ]);
  }

  /// Forms: the Form I-V and Form VI tab lists, then the layout (fields) of
  /// every form they list, so a form opens at once. Results stay in
  /// [CaseService]'s caches.
  @visibleForTesting
  static Future<void> Function() fetchForms = _fetchForms;

  /// Case lists of the tabs officers open most (Form I-V, Part VI), loaded
  /// into CaseService's cache so those tabs open with their cases.
  static const List<String> preloadedModules = ['form_1_5', 'form_6'];

  static Future<void> Function(String station) fetchCaseLists = (station) =>
      Future.wait(preloadedModules.map(
          (m) => CaseService().fetchCases(moduleKey: m, stationId: station)));

  /// How many form layouts are loaded at the same time.
  static const int formBatchSize = 4;

  static Future<void> _fetchForms() async {
    final names = <String>{};
    for (final form in const ['1_5', '6']) {
      final rows = await CaseService().fetchFormTabs(form);
      names.addAll(
        rows.map(CaseService.formTabCategory).where((n) => n.isNotEmpty),
      );
    }
    final list = names.toList();
    for (var i = 0; i < list.length; i += formBatchSize) {
      await Future.wait(
        list.skip(i).take(formBatchSize).expand((name) => [
              CaseService().fetchFormDefinition(name),
              // Its sub-types, so tapping a case type opens at once.
              CategoryNavigationHelper.getChildren(name),
            ]),
      );
    }
  }

  /// Starts loading the dashboard data for [target]. Calling it again for the
  /// same user and station does nothing while the last load is recent.
  /// Never throws; failures only mean the dashboard loads the data itself.
  static void start(PreloadTarget target) {
    final scope = target.scope;
    final startedAt = _startedAt;
    // After a login or logout the caches were cleared: load again.
    if (_scope == scope &&
        AppDataCache.currentScope == scope &&
        startedAt != null &&
        now().difference(startedAt) <= recentMaxAge) {
      return;
    }
    _scope = scope;
    _recentKey = target.recentKey;
    _startedAt = now();
    _recentResult = null;
    _recentDone = false;

    // Claim the cache for this user first, so the dashboard's own check
    // keeps (does not clear) what is loaded here.
    AppDataCache.ensureFresh(scope);

    unawaited(_safely(fetchSettings));

    final future = _safelyFetchRecent(target.recentKey);
    _recentFuture = future;
    unawaited(future.then((records) {
      if (!identical(_recentFuture, future)) return;
      _recentResult = records;
      _recentDone = true;
    }));

    // Then the Form I-V / Part VI case lists, then the form layouts, so
    // none of them slows the dashboard down.
    final station = target.recentKey;
    unawaited(future
        .then((_) => _safely(() => fetchCaseLists(station)))
        .then((_) => _safely(fetchForms)));
  }

  /// Recent Cases preloaded for [station], already loaded, or null. Taken
  /// once: later refreshes load from the server.
  static List<ModuleRecord>? takeReadyRecentCases(String station) {
    if (!_recentUsable(station) || !_recentDone) return null;
    final records = _recentResult;
    _forgetRecent();
    return records;
  }

  /// The still-running preload of Recent Cases for [station], or null.
  /// Taken once, like [takeReadyRecentCases].
  static Future<List<ModuleRecord>?>? takeRecentCases(String station) {
    if (!_recentUsable(station)) return null;
    final future = _recentFuture;
    _forgetRecent();
    return future;
  }

  /// Login, logout, a different account: drop what was preloaded.
  static void reset() {
    _scope = null;
    _startedAt = null;
    _forgetRecent();
  }

  @visibleForTesting
  static void resetForTest() {
    reset();
    now = DateTime.now;
    fetchRecent = (station) => CaseService().fetchRecentCases(station);
    fetchSettings = _fetchSettings;
    fetchForms = _fetchForms;
    fetchCaseLists = (station) => Future.wait(preloadedModules.map(
        (m) => CaseService().fetchCases(moduleKey: m, stationId: station)));
  }

  static bool _recentUsable(String station) {
    final startedAt = _startedAt;
    return _recentFuture != null &&
        _recentKey == station &&
        startedAt != null &&
        now().difference(startedAt) <= recentMaxAge;
  }

  static void _forgetRecent() {
    _recentKey = null;
    _recentFuture = null;
    _recentResult = null;
    _recentDone = false;
  }

  static Future<List<ModuleRecord>?> _safelyFetchRecent(String station) async {
    try {
      return await fetchRecent(station);
    } catch (e) {
      if (kDebugMode) debugPrint('[AppPreloader] recent cases: $e');
      return null;
    }
  }

  static Future<void> _safely(Future<void> Function() work) async {
    try {
      await work();
    } catch (e) {
      if (kDebugMode) debugPrint('[AppPreloader] $e');
    }
  }
}
