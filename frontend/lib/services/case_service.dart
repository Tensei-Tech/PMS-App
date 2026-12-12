// lib/services/case_service.dart
// PostgreSQL & Django REST powered Case Service replacing Cloud Firestore for module records.

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../modules/core/models/base_record.dart';
import '../utils/app_constants.dart';
import '../widgets/form_iv_category_button.dart';
import '../widgets/form_vi_category_button.dart';
import 'api_config.dart';
import 'api_service.dart';

/// Concurrency gate limiting in-flight requests to PostgreSQL backend to [maxConcurrent]
class _ConcurrencyGate {
  final int maxConcurrent;
  int _running = 0;
  final List<Completer<void>> _waiters = [];

  _ConcurrencyGate({this.maxConcurrent = 4});

  Future<T> run<T>(Future<T> Function() task) async {
    while (_running >= maxConcurrent) {
      final completer = Completer<void>();
      _waiters.add(completer);
      await completer.future;
    }
    _running++;
    try {
      return await task();
    } finally {
      _running--;
      if (_waiters.isNotEmpty) {
        final next = _waiters.removeAt(0);
        next.complete();
      }
    }
  }
}

class CaseService {
  static final CaseService _instance = CaseService._internal();
  factory CaseService() => _instance;
  CaseService._internal();

  static final _ConcurrencyGate _gate = _ConcurrencyGate(maxConcurrent: 4);

  final ApiService _api = ApiService();
  final Map<String, List<ModuleRecord>> _casesCache = {};
  final Map<String, DateTime> _casesCacheTime = {};

  /// How long a fetched case list is reused without asking the server.
  /// Saves and deletes refresh it at once (forceRefresh), so this only
  /// delays changes made on another phone.
  static const Duration casesFreshFor = Duration(minutes: 2);

  /// Case-list loads still running, so a screen opened during the splash
  /// preload waits for that load instead of starting a second one.
  final Map<String, Future<List<ModuleRecord>>> _casesInFlight = {};

  /// Fetch cases for a specific module and station from Django PostgreSQL backend
  Future<List<ModuleRecord>> fetchCases({
    required String moduleKey,
    required String stationId,
    bool forceRefresh = false,
  }) async {
    final cacheKey = '$moduleKey:$stationId';
    final cachedRecords = _casesCache[cacheKey];
    final cachedTime = _casesCacheTime[cacheKey];

    if (!forceRefresh && cachedRecords != null && cachedTime != null) {
      final cacheAge = DateTime.now().difference(cachedTime);
      if (cacheAge < casesFreshFor) {
        return cachedRecords;
      }
    }
    final running = _casesInFlight[cacheKey];
    if (!forceRefresh && running != null) return running;

    final future = _fetchCasesFromServer(moduleKey, stationId, cacheKey);
    _casesInFlight[cacheKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_casesInFlight[cacheKey], future)) {
        _casesInFlight.remove(cacheKey);
      }
    }
  }

  Future<List<ModuleRecord>> _fetchCasesFromServer(
    String moduleKey,
    String stationId,
    String cacheKey,
  ) async {
    final token = await _api.getAuthToken();
    if (token == null || token.isEmpty || _api.isTokenExpired(token)) {
      return _casesCache[cacheKey] ?? [];
    }

    return _gate.run(() async {
      try {
        final response = await _api.get(
          ApiConfig.cases,
          queryParameters: {'module_key': moduleKey, 'station_name': stationId},
        );

        if (response.isSuccess) {
          final data = response.data;
          List<dynamic> list = [];
          if (data is List) {
            list = data;
          } else if (data is Map<String, dynamic>) {
            list = (data['results'] as List?) ?? (data['cases'] as List?) ?? [];
          }

          final records = list
              .map(
                (item) => ModuleRecord.fromMap(
                  Map<String, dynamic>.from(item as Map),
                  item['id']?.toString(),
                ),
              )
              .toList();
          _casesCache[cacheKey] = records;
          _casesCacheTime[cacheKey] = DateTime.now();
          return records;
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[$moduleKey] CaseService.fetchCases exception: $e');
        }
      }
      return _casesCache[cacheKey] ?? [];
    });
  }

  /// Fetch single-query aggregated counts for dashboard tiles
  Future<Map<String, dynamic>> fetchCounts({String? stationName}) async {
    final token = await _api.getAuthToken();
    if (token == null || token.isEmpty || _api.isTokenExpired(token)) {
      return {};
    }

    return _gate.run(() async {
      try {
        final response = await _api.get(
          '${ApiConfig.baseUrl}/cases/counts/',
          queryParameters: stationName != null && stationName.isNotEmpty
              ? {'station_name': stationName}
              : null,
        );
        if (response.isSuccess && response.data is Map) {
          return Map<String, dynamic>.from(response.data as Map);
        }
      } catch (e) {
        if (kDebugMode) debugPrint('[CaseService] fetchCounts error: $e');
      }
      return {};
    });
  }

  /// The latest cases of every type, newest first (dashboard Recent Cases).
  /// [stationId] is the officer's station, or 'ALL' for every station the
  /// server lets them see. Null when they could not be loaded.
  Future<List<ModuleRecord>?> fetchRecentCases(
    String stationId, {
    int limit = 100,
  }) async {
    final token = await _api.getAuthToken();
    if (token == null || token.isEmpty || _api.isTokenExpired(token)) {
      return null;
    }

    return _gate.run(() async {
      try {
        final response = await _api.get(
          ApiConfig.cases,
          queryParameters: {
            'station_name': stationId.trim(),
            'page_size': '$limit',
          },
        );

        if (response.isSuccess) {
          final data = response.data;
          List<dynamic> list = [];
          if (data is List) {
            list = data;
          } else if (data is Map<String, dynamic>) {
            list = (data['results'] as List?) ?? (data['cases'] as List?) ?? [];
          }

          return list
              .map(
                (item) => ModuleRecord.fromMap(
                  Map<String, dynamic>.from(item as Map),
                  item['id']?.toString(),
                ),
              )
              .toList();
        }
        if (kDebugMode) {
          debugPrint(
            '[CaseService] fetchRecentCases failed: HTTP ${response.statusCode} ${response.errorMessage}',
          );
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[CaseService] fetchRecentCases exception: $e');
        }
      }
      return null;
    });
  }

  /// Every case of a station (Crime Analytics): GET /api/cases/?station_name=
  /// page by page (the server sends at most 100 a page). [stationId] is the
  /// station, or 'ALL' for every station the server lets the officer see.
  /// Null when they could not be loaded.
  Future<List<ModuleRecord>?> fetchAllStationCases(
    String stationId, {
    int maxPages = 100,
  }) async {
    final records = <ModuleRecord>[];
    try {
      for (var page = 1; page <= maxPages; page++) {
        final response = await _gate.run(() => _api.get(
              ApiConfig.cases,
              queryParameters: {
                'station_name': stationId.trim(),
                'page_size': '100',
                'page': '$page',
              },
            ));
        if (!response.isSuccess) return page == 1 ? null : records;
        final data = response.data;
        List<dynamic> list = const [];
        var hasNext = false;
        if (data is List) {
          list = data;
        } else if (data is Map) {
          list = (data['results'] as List?) ?? (data['cases'] as List?) ?? [];
          hasNext = data['next'] != null;
        }
        for (final item in list) {
          if (item is Map) {
            records.add(ModuleRecord.fromMap(
                Map<String, dynamic>.from(item), item['id']?.toString()));
          }
        }
        if (!hasNext) break;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[CaseService] fetchAllStationCases: $e');
      return records.isEmpty ? null : records;
    }
    return records;
  }

  /// Cases the signed-in officer created: GET /api/cases/mine/?scope=
  /// ([scope] is 'all', 'pending' or 'disposal').
  Future<List<ModuleRecord>> fetchMyCases({String scope = 'all'}) async {
    try {
      final response = await _api.get(
        '${ApiConfig.cases}mine/',
        queryParameters: {'scope': scope},
      );
      final data = response.data;
      if (response.isSuccess && data is List) {
        return data
            .map((item) => ModuleRecord.fromMap(
                  Map<String, dynamic>.from(item as Map),
                  item['id']?.toString(),
                ))
            .toList();
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[CaseService] fetchMyCases exception: $e');
    }
    return [];
  }

  /// Fetch cases assigned to the current officer from Django backend
  Future<List<ModuleRecord>> fetchAssignedCases({
    bool activeOnly = true,
  }) async {
    final token = await _api.getAuthToken();
    if (token == null || token.isEmpty || _api.isTokenExpired(token)) {
      return [];
    }

    try {
      final response = await _api.get(
        '${ApiConfig.cases}assigned-to-me/',
        queryParameters: {'active_only': activeOnly.toString()},
      );

      if (response.isSuccess) {
        final data = response.data;
        List<dynamic> list = [];
        if (data is List) {
          list = data;
        } else if (data is Map<String, dynamic>) {
          list = (data['results'] as List?) ?? (data['cases'] as List?) ?? [];
        }

        return list
            .map(
              (item) => ModuleRecord.fromMap(
                Map<String, dynamic>.from(item as Map),
                item['id']?.toString(),
              ),
            )
            .toList();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchAssignedCases exception: $e');
      }
    }
    return [];
  }

  static final StreamController<ModuleRecord> _caseUpdatedStream =
      StreamController<ModuleRecord>.broadcast();
  static final StreamController<String> _caseDeletedStream =
      StreamController<String>.broadcast();

  Stream<ModuleRecord> get onCaseUpdated => _caseUpdatedStream.stream;
  Stream<String> get onCaseDeleted => _caseDeletedStream.stream;

  void notifyCaseUpdated(ModuleRecord record) {
    invalidateCache();
    _caseUpdatedStream.add(record);
  }

  void notifyCaseDeleted(String id) {
    invalidateCache();
    _caseDeletedStream.add(id);
  }

  /// Invalidate cases cache
  void invalidateCache([String? moduleKey, String? stationId]) {
    if (moduleKey != null && stationId != null) {
      final key = '$moduleKey:$stationId';
      _casesCache.remove(key);
      _casesCacheTime.remove(key);
    } else {
      _casesCache.clear();
      _casesCacheTime.clear();
      _allCategoriesCache = null;
    }
  }

  /// Clear in-memory cases cache
  void clearCache() => invalidateCache();

  /// Create a new case record in PostgreSQL backend
  /// Why the last [saveCase] failed, as the server said it (e.g. "CR number 12
  /// is already used in Murder. ..."); null after a successful save.
  String? lastSaveError;

  Future<bool> saveCase(ModuleRecord record, {bool isCreate = true}) async {
    lastSaveError = null;
    try {
      invalidateCache(record.moduleKey, record.stationName);
      final payload = record.toDjangoMap();
      ApiResponse response;
      if (isCreate) {
        response = await _api.post(ApiConfig.cases, body: payload);
      } else {
        final url = '${ApiConfig.cases}${record.id}/';
        response = await _api.put(url, body: payload);
      }
      if (response.isSuccess) {
        invalidateCache();
        notifyCaseUpdated(record);
      } else {
        lastSaveError = response.errorMessage;
      }
      return response.isSuccess;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] saveCase exception: $e');
      }
      return false;
    }
  }

  /// Delete a case record in PostgreSQL backend
  Future<bool> deleteCase(String id) async {
    try {
      invalidateCache();
      final url = '${ApiConfig.cases}$id/';
      final response = await _api.delete(url);
      if (response.isSuccess) {
        invalidateCache();
        notifyCaseDeleted(id);
      }
      return response.isSuccess;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] deleteCase exception: $e');
      }
      return false;
    }
  }

  /// Fetch a single case record by ID dynamically from Django PostgreSQL backend: GET /api/cases/{id}/
  Future<ModuleRecord?> fetchCaseById(String caseId) async {
    if (caseId.trim().isEmpty) return null;
    final token = await _api.getAuthToken();
    if (token == null || token.isEmpty || _api.isTokenExpired(token)) {
      return null;
    }

    return _gate.run(() async {
      try {
        final url = '${ApiConfig.cases}$caseId/';
        final response = await _api.get(url);
        if (response.isSuccess && response.data is Map) {
          final data = Map<String, dynamic>.from(response.data as Map);
          return ModuleRecord.fromMap(data, data['id']?.toString() ?? caseId);
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[CaseService] fetchCaseById exception: $e');
        }
      }
      return null;
    });
  }

  /// Fetch full case details as Map by ID: GET /api/cases/{id}/
  Future<Map<String, dynamic>?> fetchCaseDetailsMap(String caseId) async {
    if (caseId.trim().isEmpty) return null;
    try {
      final url = '${ApiConfig.cases}$caseId/';
      final response = await _api.get(url);
      if (response.isSuccess && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchCaseDetailsMap exception: $e');
      }
    }
    return null;
  }

  /// Fetch Case PDF report payload from Django backend: GET /api/cases/{id}/pdf/
  Future<Map<String, dynamic>?> fetchCasePdfData(String caseId) async {
    if (caseId.trim().isEmpty) return null;
    try {
      final url = '${ApiConfig.cases}$caseId/pdf/';
      final response = await _api.get(url);
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchCasePdfData exception: $e');
      }
    }
    return null;
  }

  /// The case as a server-made PDF in the RTI report style:
  /// GET /api/cases/{id}/report-pdf/
  /// [report] picks another report of the case (e.g. 'preventive').
  Future<Uint8List?> fetchCaseReportPdfBytes(String caseId,
      {String? report}) async {
    if (caseId.trim().isEmpty) return null;
    try {
      final token = await _api.getAuthToken();
      final headers = <String, String>{};
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
      final uri = Uri.parse('${ApiConfig.cases}$caseId/report-pdf/'
          '${report == null ? '' : '?report=$report'}');
      final response =
          await ApiService.activeHttpClient.get(uri, headers: headers);
      if (response.statusCode == 200) {
        return response.bodyBytes;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchCaseReportPdfBytes exception: $e');
      }
    }
    return null;
  }

  final Map<String, List<Map<String, dynamic>>> _childrenCache = {};

  /// Fetch child categories for a category ID or name: GET /api/categories/{id}/children/
  Future<List<Map<String, dynamic>>> fetchCategoryChildren(
    dynamic categoryIdOrName, {
    String? stationName,
    bool forceRefresh = false,
  }) async {
    final key = '$categoryIdOrName:${stationName ?? ''}';
    if (!forceRefresh && _childrenCache.containsKey(key)) {
      if (_staleChildren.remove(key)) {
        unawaited(fetchCategoryChildren(categoryIdOrName,
            stationName: stationName, forceRefresh: true));
      }
      return _childrenCache[key]!;
    }
    try {
      final encoded = Uri.encodeComponent(categoryIdOrName.toString().trim());
      final url = '${ApiConfig.baseUrl}/categories/$encoded/children/';
      final response = await _api.get(
        url,
        queryParameters: stationName != null && stationName.isNotEmpty
            ? {'station_name': stationName}
            : null,
      );
      if (response.isSuccess && response.data is List) {
        final list = (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _childrenCache[key] = list;
        _staleChildren.remove(key);
        return list;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchCategoryChildren exception: $e');
      }
    }
    // Offline or server error: keep the last list rather than "no children".
    return _childrenCache[key] ?? [];
  }

  /// Fetch unified dashboard tabs (Groups 1-5 & Part 6 + All Standalone Tabs):
  /// GET /api/categories/dashboard-tabs/?station_name=...
  Future<Map<String, dynamic>?> fetchDashboardTabs({
    String? stationName,
  }) async {
    try {
      final url = '${ApiConfig.baseUrl}/categories/dashboard-tabs/';
      final response = await _api.get(
        url,
        queryParameters: stationName != null && stationName.isNotEmpty
            ? {'station_name': stationName}
            : null,
      );
      if (response.isSuccess && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchDashboardTabs exception: $e');
      }
    }
    return null;
  }

  List<Map<String, dynamic>>? _allCategoriesCache;
  List<Map<String, dynamic>>? _dashboardToolsCache;

  /// Clear in-memory categories cache, including cached category children
  /// and dynamic dashboard tools cache.
  void clearCategoryCache() {
    _allCategoriesCache = null;
    _dashboardToolsCache = null;
    _tabListCache.clear();
    _childrenCache.clear();
    _staleTabLists.clear();
    _staleChildren.clear();
  }

  /// Same user, but the lists are old: keep showing them, and fetch each one
  /// again in the background the next time it is asked for. (Clearing them
  /// made every screen show a spinner again every 10 minutes.)
  void markCategoryCacheStale() {
    _allCategoriesCache = null;
    _dashboardToolsCache = null;
    _staleTabLists
      ..clear()
      ..addAll(_tabListCache.keys);
    _staleChildren
      ..clear()
      ..addAll(_childrenCache.keys);
  }

  /// Cached lists that are shown at once but refreshed in the background.
  final Set<String> _staleTabLists = {};
  final Set<String> _staleChildren = {};

  /// Lists of tabs from the database, kept per session (in memory) and on the
  /// device (SharedPreferences), keyed by API route. When the backend cannot
  /// be reached, or has no such table yet (empty list), the last list it sent
  /// is used, so a phone with poor network keeps the right tabs.
  final Map<String, List<Map<String, dynamic>>> _tabListCache = {};
  static const String _deviceCachePrefix = 'tab_list_cache:';

  Future<List<Map<String, dynamic>>> _fetchTabList(String route,
      {bool forceRefresh = false}) async {
    if (!forceRefresh && _tabListCache.containsKey(route)) {
      if (_staleTabLists.remove(route)) {
        unawaited(_fetchTabList(route, forceRefresh: true));
      }
      return _tabListCache[route]!;
    }
    try {
      final response = await _api.get('${ApiConfig.baseUrl}/$route');
      if (response.isSuccess && response.data is List) {
        final rows = (response.data as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (rows.isNotEmpty) {
          _tabListCache[route] = rows;
          await _saveOnDevice(route, rows);
          return rows;
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] _fetchTabList($route) exception: $e');
      }
    }
    final saved = await _loadFromDevice(route);
    if (saved.isNotEmpty) _tabListCache[route] = saved;
    return saved;
  }

  Future<void> _saveOnDevice(
      String route, List<Map<String, dynamic>> rows) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_deviceCachePrefix$route', jsonEncode(rows));
    } catch (_) {
      // a missing copy only means the built-in list is used offline
    }
  }

  Future<List<Map<String, dynamic>>> _loadFromDevice(String route) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_deviceCachePrefix$route');
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static String _formTabsRoute(String form) =>
      form == '6' ? 'categories/form-6-tabs/' : 'categories/form-1-5-tabs/';

  /// Prime the Form tabs list ([form] '1_5' or '6') with API-shaped rows,
  /// e.g. in tests.
  void setFormTabsCache(String form, List<Map<String, dynamic>> rows) {
    _tabListCache[_formTabsRoute(form)] = rows;
  }

  /// Case-type tabs of a Form screen, in display order: [form] '1_5' reads
  /// table form_1_5_tabs ("1 to 5"), '6' reads form_6_tabs (Part 6). Each row
  /// has tab_name (shown), category_name (the linked case category, null when
  /// not linked), label_mr / label_hi. Empty when neither the backend nor the
  /// device has the list, so the screen keeps its old list.
  Future<List<Map<String, dynamic>>> fetchFormTabs(String form,
      {bool forceRefresh = false}) async {
    final rows =
        (await _fetchTabList(_formTabsRoute(form), forceRefresh: forceRefresh))
            .where((t) => t['is_active'] != false)
            .where((t) => (t['tab_name'] ?? '').toString().trim().isNotEmpty)
            .toList();
    final categories = rows.map(formTabCategory).toList();
    if (form == '6') {
      updateDynamicFormVICategories(categories);
    } else {
      updateDynamicFormIVCategories(categories);
    }
    return rows;
  }

  /// The case category a Form tab row lists: its linked category, else the
  /// category named like the tab.
  static String formTabCategory(Map<String, dynamic> row) {
    final linked = row['category_name']?.toString().trim() ?? '';
    return linked.isNotEmpty ? linked : row['tab_name'].toString().trim();
  }

  /// Sub-tabs of dashboard tiles (table dashboard_subtabs):
  /// GET /api/categories/dashboard-subtabs/. Empty when neither the backend
  /// nor the device has them, so the screens keep their built-in sub-tabs.
  Future<List<Map<String, dynamic>>> fetchDashboardSubtabs({
    bool forceRefresh = false,
  }) =>
      _fetchTabList('categories/dashboard-subtabs/',
          forceRefresh: forceRefresh);

  /// Every home dashboard tile (table dashboard_tiles), in display order:
  /// GET /api/categories/dashboard-tiles/. Empty when neither the backend nor
  /// the device has them, so the dashboard keeps its built-in grid.
  Future<List<Map<String, dynamic>>> fetchDashboardTiles({
    bool forceRefresh = false,
  }) =>
      _fetchTabList('categories/dashboard-tiles/', forceRefresh: forceRefresh);

  /// Prime or mock dashboard tools cache
  void setDashboardToolsCache(List<Map<String, dynamic>> tools) {
    _dashboardToolsCache = tools;
  }

  /// Fetch dynamic dashboard tools: GET /api/categories/dashboard-tools/
  Future<List<Map<String, dynamic>>> fetchDashboardTools({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _dashboardToolsCache != null) {
      return _dashboardToolsCache!;
    }
    try {
      final url = '${ApiConfig.baseUrl}/categories/dashboard-tools/';
      final response = await _api.get(url);
      if (response.isSuccess && response.data is List) {
        _dashboardToolsCache = (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        return _dashboardToolsCache!;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchDashboardTools exception: $e');
      }
    }
    return _dashboardToolsCache ?? [];
  }

  @visibleForTesting
  void primeChildrenCacheForTest(
          String key, List<Map<String, dynamic>> children) =>
      _childrenCache[key] = children;

  @visibleForTesting
  bool hasChildrenCacheForTest(String key) => _childrenCache.containsKey(key);

  /// Prime or mock categories cache
  void setCategoriesCache(List<Map<String, dynamic>> categories) {
    _allCategoriesCache = categories;
  }

  /// Fetch all master categories: GET /api/categories/
  Future<List<Map<String, dynamic>>> fetchAllCategories({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _allCategoriesCache != null) {
      return _allCategoriesCache!;
    }
    try {
      final url = '${ApiConfig.baseUrl}/categories/';
      final response = await _api.get(url);
      if (response.isSuccess && response.data is List) {
        _allCategoriesCache = (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        return _allCategoriesCache!;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchAllCategories exception: $e');
      }
    }
    return _allCategoriesCache ?? [];
  }

  /// Fetch standalone categories: GET /api/categories/standalone/?station_name=...
  Future<List<Map<String, dynamic>>> fetchStandaloneCategories({
    String? stationName,
  }) async {
    try {
      final url = '${ApiConfig.baseUrl}/categories/standalone/';
      final response = await _api.get(
        url,
        queryParameters: stationName != null && stationName.isNotEmpty
            ? {'station_name': stationName}
            : null,
      );
      if (response.isSuccess && response.data is List) {
        return (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchStandaloneCategories exception: $e');
      }
    }
    return [];
  }

  /// Fetch all category groups: GET /api/groups/
  Future<List<Map<String, dynamic>>> fetchGroups({
    String? stationName,
  }) async {
    try {
      final url = '${ApiConfig.baseUrl}/groups/';
      final response = await _api.get(
        url,
        queryParameters: stationName != null && stationName.isNotEmpty
            ? {'station_name': stationName}
            : null,
      );
      if (response.isSuccess && response.data is List) {
        return (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchGroups exception: $e');
      }
    }
    return [];
  }

  /// Fetch categories for a specific group (e.g. 1 for '1 to 5', 2 for 'Part 6'):
  /// GET /api/groups/{groupId}/categories/
  Future<List<Map<String, dynamic>>> fetchGroupCategories(
    int groupId, {
    String? stationName,
  }) async {
    try {
      final url = '${ApiConfig.baseUrl}/groups/$groupId/categories/';
      final response = await _api.get(
        url,
        queryParameters: stationName != null && stationName.isNotEmpty
            ? {'station_name': stationName}
            : null,
      );
      if (response.isSuccess && response.data is List) {
        final list = (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final names = list
            .map((c) =>
                (c['category_name'] ?? c['name'] ?? '').toString().trim())
            .where((n) => n.isNotEmpty)
            .toList();
        if (groupId == 1 && names.isNotEmpty) {
          updateDynamicFormIVCategories(names);
        } else if (groupId == 2 && names.isNotEmpty) {
          updateDynamicFormVICategories(names);
        }
        return list;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchGroupCategories exception: $e');
      }
    }
    return [];
  }

  /// Priority 3: Fetch all administrative divisions: GET /api/divisions/
  Future<List<Map<String, dynamic>>> fetchDivisions({String? stateId}) async {
    try {
      final url = '${ApiConfig.baseUrl}/divisions/';
      final response = await _api.get(
        url,
        queryParameters: stateId != null && stateId.isNotEmpty
            ? {'state_id': stateId}
            : null,
      );
      if (response.isSuccess && response.data is List) {
        return (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchDivisions exception: $e');
      }
    }
    return [];
  }

  /// Priority 3: Fetch districts, optionally filtered by division: GET /api/districts/?division_id=...
  Future<List<Map<String, dynamic>>> fetchDistricts(
      {dynamic divisionId}) async {
    try {
      final url = '${ApiConfig.baseUrl}/districts/';
      final response = await _api.get(
        url,
        queryParameters: divisionId != null && divisionId.toString().isNotEmpty
            ? {'division_id': divisionId.toString()}
            : null,
      );
      if (response.isSuccess && response.data is List) {
        return (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchDistricts exception: $e');
      }
    }
    return [];
  }

  /// Priority 3: Fetch police stations, optionally filtered by district: GET /api/stations/?district_id=...
  Future<List<Map<String, dynamic>>> fetchStations({dynamic districtId}) async {
    try {
      final url = '${ApiConfig.baseUrl}/stations/';
      final response = await _api.get(
        url,
        queryParameters: districtId != null && districtId.toString().isNotEmpty
            ? {'district_id': districtId.toString()}
            : null,
      );
      if (response.isSuccess && response.data is List) {
        return (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchStations exception: $e');
      }
    }
    return [];
  }

  /// Fetch cases for a specific category: GET /api/categories/{id}/cases/
  Future<List<ModuleRecord>> fetchCategoryCases(
    dynamic categoryIdOrName, {
    String? stationName,
    String? status,
    String? search,
  }) async {
    try {
      final encoded = Uri.encodeComponent(categoryIdOrName.toString().trim());
      final url = '${ApiConfig.baseUrl}/categories/$encoded/cases/';
      final params = <String, dynamic>{};
      if (stationName != null && stationName.isNotEmpty) {
        params['station_name'] = stationName;
      }
      if (status != null && status.isNotEmpty) {
        params['status'] = status;
      }
      if (search != null && search.isNotEmpty) {
        params['search'] = search;
      }

      final response = await _api.get(
        url,
        queryParameters: params.isNotEmpty ? params : null,
      );

      if (response.isSuccess && response.data is Map) {
        final data = response.data as Map;
        final rawCases = data['cases'];
        if (rawCases is List) {
          return rawCases
              .map(
                (item) => ModuleRecord.fromMap(
                  Map<String, dynamic>.from(item as Map),
                  item['id']?.toString(),
                ),
              )
              .toList();
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchCategoryCases exception: $e');
      }
    }
    return [];
  }

  final Map<String, Map<String, dynamic>> _formDefCache = {};

  /// Fetch dynamic form definition for a category: GET /api/categories/{id}/form-definition/
  Future<Map<String, dynamic>?> fetchFormDefinition(
    dynamic categoryIdOrName, {
    String? caseId,
    List<dynamic>? sectionIds,
    List<dynamic>? sections,
    bool forceRefresh = false,
  }) async {
    final secList = sections ?? sectionIds;
    final cacheKey =
        '$categoryIdOrName:${caseId ?? ''}:${secList?.map((s) => s.toString()).join(',') ?? ''}';
    if (!forceRefresh && _formDefCache.containsKey(cacheKey)) {
      return _formDefCache[cacheKey];
    }
    try {
      final encoded = Uri.encodeComponent(categoryIdOrName.toString().trim());
      final url = '${ApiConfig.baseUrl}/categories/$encoded/form-definition/';
      final params = <String, dynamic>{};
      if (caseId != null && caseId.isNotEmpty) {
        params['case_id'] = caseId;
      }
      if (secList != null && secList.isNotEmpty) {
        final secJoined = secList
            .map((s) => s.toString().trim())
            .where((s) => s.isNotEmpty)
            .join(',');
        if (secJoined.isNotEmpty) {
          params['sections'] = secJoined;
        }
      }

      final response = await _api.get(
        url,
        queryParameters: params.isNotEmpty ? params : null,
      );

      if (response.isSuccess && response.data is Map) {
        final def = Map<String, dynamic>.from(response.data as Map);
        _formDefCache[cacheKey] = def;
        return def;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchFormDefinition exception: $e');
      }
    }
    return null;
  }

  /// Fetch reference list of all Acts
  Future<List<Map<String, dynamic>>> fetchActs() async {
    try {
      final response = await _api.get(ApiConfig.acts);
      if (response.isSuccess && response.data is List) {
        return (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchActs exception: $e');
      }
    }
    return [];
  }

  /// Fetch reference list of Sections, optionally filtered by actId
  Future<List<Map<String, dynamic>>> fetchActSections({dynamic actId}) async {
    try {
      final params = <String, dynamic>{};
      if (actId != null && actId.toString().trim().isNotEmpty) {
        params['act_id'] = actId.toString().trim();
      }
      final response = await _api.get(
        ApiConfig.actSections,
        queryParameters: params.isNotEmpty ? params : null,
      );
      if (response.isSuccess && response.data is List) {
        return (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchActSections exception: $e');
      }
    }
    return [];
  }

  /// Fetch reference list of Subsections, optionally filtered by sectionId
  Future<List<Map<String, dynamic>>> fetchActSubsections(
      {dynamic sectionId}) async {
    try {
      final params = <String, dynamic>{};
      if (sectionId != null && sectionId.toString().trim().isNotEmpty) {
        params['section_id'] = sectionId.toString().trim();
      }
      final response = await _api.get(
        ApiConfig.actSubsections,
        queryParameters: params.isNotEmpty ? params : null,
      );
      if (response.isSuccess && response.data is List) {
        return (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchActSubsections exception: $e');
      }
    }
    return [];
  }

  /// Fetch list of official police designations from public_master
  Future<List<Map<String, dynamic>>> fetchDesignations() async {
    try {
      final response = await _api.get(ApiConfig.designations);
      if (response.isSuccess && response.data is List) {
        final list = (response.data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        PoliceDesignations.updateFromBackend(list);
        return list;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CaseService] fetchDesignations exception: $e');
      }
    }
    return [];
  }
}
