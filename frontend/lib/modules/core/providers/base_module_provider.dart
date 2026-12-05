import 'package:flutter/material.dart';
import 'package:collection/collection.dart';
import 'package:uuid/uuid.dart';
import 'dart:async';
import '../models/base_record.dart';
import '../../../services/case_service.dart';
import '../../../utils/case_visibility.dart';
import '../../../utils/ad_disposal_helper.dart';

class BaseModuleProvider extends ChangeNotifier {
  final String moduleKey;
  CaseService get _caseService => CaseService();

  /// Test hooks that stand in for the backend; null in the app.
  @visibleForTesting
  Future<bool> Function(ModuleRecord record, bool isCreate)? saveCaseForTest;
  @visibleForTesting
  Future<List<ModuleRecord>> Function()? fetchCasesForTest;
  @visibleForTesting
  Future<bool> Function(String id)? deleteCaseForTest;
  Timer? _pollTimer;
  List<ModuleRecord> _records = [];
  final Set<String> _deletedIds = {};

  /// Local edits the backend has not confirmed yet (failed or in-flight save),
  /// keyed by record id. A refresh only replaces records with what the backend
  /// returns, so these are laid back on top until a save goes through.
  final Map<String, ModuleRecord> _unsynced = {};
  String _stationId = '';
  // False when _stationId is a district or 'ALL' (officer with no station):
  // the backend narrows by it, so records are not filtered by station here.
  bool _stationIsOwn = true;
  String _uid = '';
  CaseVisibilityMode _visibilityMode = CaseVisibilityMode.ownCasesOnly;

  bool _hasFetched = false;
  bool get hasFetched => _hasFetched;
  bool _isLoading = false;
  bool get isLoading => _isLoading;
  String? _errorMessage;
  String? get errorMessage => _errorMessage;
  bool get hasError => _errorMessage != null;
  StreamSubscription<ModuleRecord>? _caseUpdateSub;
  StreamSubscription<String>? _caseDeleteSub;

  BaseModuleProvider(this.moduleKey) {
    _caseUpdateSub = _caseService.onCaseUpdated.listen((record) {
      if (_hasFetched && _uid.isNotEmpty) {
        _fetchCases(forceRefresh: true);
      }
    });
    _caseDeleteSub = _caseService.onCaseDeleted.listen((id) {
      if (_hasFetched && _uid.isNotEmpty) {
        _fetchCases(forceRefresh: true);
      }
    });
  }

  void clearStationContext({bool clearRecords = false}) {
    _pollTimer?.cancel();
    _pollTimer = null;
    _stationId = '';
    _uid = '';
    _hasFetched = false;
    if (clearRecords) {
      _records = [];
      _deletedIds.clear();
      _unsynced.clear();
    }
    notifyListeners();
  }

  void setStationContext({
    required String stationId,
    required String uid,
    required CaseVisibilityMode visibilityMode,
    bool stationIsOwn = true,
  }) {
    if (uid.isEmpty) {
      clearStationContext();
      return;
    }

    final effectiveStation = stationId.isNotEmpty ? stationId : 'ALL';
    final hasChanged = _stationId != effectiveStation ||
        _uid != uid ||
        _visibilityMode != visibilityMode ||
        _stationIsOwn != stationIsOwn;

    if (hasChanged) {
      _stationId = effectiveStation;
      _stationIsOwn = stationIsOwn;
      _uid = uid;
      _visibilityMode = visibilityMode;
      _records = [];
      _deletedIds.clear();
      _unsynced.clear();
      _hasFetched = false;
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  /// Lazy loader: Only fetches data when the module tab or screen is actively viewed.
  Future<void> ensureInitialized({bool forceRefresh = false}) async {
    if ((!_hasFetched || forceRefresh) && _uid.isNotEmpty) {
      _hasFetched = true;
      await _fetchCases(forceRefresh: forceRefresh);
    }
  }

  Future<void> _fetchCases({bool forceRefresh = false}) async {
    if (_uid.isEmpty) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final fetched = fetchCasesForTest != null
          ? await fetchCasesForTest!()
          : await _caseService.fetchCases(
              moduleKey: moduleKey,
              stationId: _stationId,
              forceRefresh: forceRefresh,
            );

      final Map<String, ModuleRecord> merged = {};
      for (final r in fetched) {
        if (!_deletedIds.contains(r.id)) {
          merged[r.id] = r;
        }
      }
      // Keep unsaved local edits; the user's version wins over the server's
      for (final r in _unsynced.values) {
        if (!_deletedIds.contains(r.id)) {
          merged[r.id] = r;
        }
      }
      final mergedList = merged.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

      _records = CaseVisibility.filterRecords(
        mergedList,
        uid: _uid,
        mode: _visibilityMode,
        stationName: _stationIsOwn ? _stationId : null,
      );
      notifyListeners();
    } catch (e) {
      debugPrint('[$moduleKey] CaseService fetch error: $e');
      if (_records.isEmpty) {
        _errorMessage = 'Failed to load cases. Check connection.';
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() => _fetchCases(forceRefresh: true);

  void seedDemoRecords(List<ModuleRecord> demoRecords) {
    if (_records.isEmpty) {
      _records = List.from(demoRecords);
      notifyListeners();
    }
  }

  /// Back-compat shim for form screens that only inject station + uid.
  void setStationId(String stationId, {String createdBy = ''}) {
    setStationContext(
      stationId: stationId,
      uid: createdBy,
      visibilityMode: CaseVisibilityMode.stationWide,
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _caseUpdateSub?.cancel();
    _caseDeleteSub?.cancel();
    super.dispose();
  }

  List<ModuleRecord> get records => _records;
  int get totalCount => _records.length;
  int get openCount =>
      _records.where((r) => isRecordPending(r) && r.status == 'Open').length;
  int get activeCount => _records.where((r) => isRecordPending(r)).length;
  int get resolvedCount => _records.where((r) => r.status == 'Resolved').length;
  int get closedCount => _records.where(isRecordDisposal).length;

  String get stationId => _stationId;
  String get createdBy => _uid;

  ModuleRecord? getById(String id) {
    return _records.firstWhereOrNull((r) => r.id == id);
  }

  List<ModuleRecord> getFilteredRecords(String? subCategory) {
    if (subCategory == null ||
        subCategory.trim().isEmpty ||
        subCategory == 'All' ||
        subCategory.toLowerCase() == moduleKey.toLowerCase()) {
      return records;
    }
    return records.where((r) => r.subCategory == subCategory).toList();
  }

  int getFilteredTotalCount(String? subCategory) {
    if (subCategory == null ||
        subCategory.trim().isEmpty ||
        subCategory == 'All' ||
        subCategory.toLowerCase() == moduleKey.toLowerCase()) {
      return totalCount;
    }
    return records.where((r) => r.subCategory == subCategory).length;
  }

  int getFilteredOpenCount(String? subCategory) {
    if (subCategory == null ||
        subCategory.trim().isEmpty ||
        subCategory == 'All' ||
        subCategory.toLowerCase() == moduleKey.toLowerCase()) {
      return openCount;
    }
    return records
        .where((r) => r.subCategory == subCategory && r.status == 'Open')
        .length;
  }

  int getFilteredActiveCount(String? subCategory) {
    if (subCategory == null ||
        subCategory.trim().isEmpty ||
        subCategory == 'All' ||
        subCategory.toLowerCase() == moduleKey.toLowerCase()) {
      return activeCount;
    }
    return records
        .where((r) => r.subCategory == subCategory && r.status == 'Active')
        .length;
  }

  int getFilteredResolvedCount(String? subCategory) {
    if (subCategory == null ||
        subCategory.trim().isEmpty ||
        subCategory == 'All' ||
        subCategory.toLowerCase() == moduleKey.toLowerCase()) {
      return resolvedCount;
    }
    return records
        .where((r) => r.subCategory == subCategory && r.status == 'Resolved')
        .length;
  }

  int getFilteredClosedCount(String? subCategory) {
    if (subCategory == null ||
        subCategory.trim().isEmpty ||
        subCategory == 'All' ||
        subCategory.toLowerCase() == moduleKey.toLowerCase()) {
      return closedCount;
    }
    return records
        .where((r) => r.subCategory == subCategory && isRecordDisposal(r))
        .length;
  }

  Future<void> addRecord(ModuleRecord record) async {
    if (record.moduleKey != moduleKey) {
      throw ArgumentError(
        'Cannot add a ${record.moduleKey} record into $moduleKey module!',
      );
    }
    // Status (e.g. A.D. Disposal) is set by the backend on save
    final enriched = record.copyWith(
      stationName: record.stationName.isEmpty ? _stationId : record.stationName,
      createdBy: record.createdBy.isEmpty ? _uid : record.createdBy,
      assignedOfficerUid: record.assignedOfficerUid ??
          (_uid.isNotEmpty ? _uid : record.assignedOfficerUid),
    );

    _deletedIds.remove(enriched.id);

    // Optimistic local add so UI updates instantly and stays permanently
    final existingIdx = _records.indexWhere((r) => r.id == enriched.id);
    if (existingIdx >= 0) {
      _records[existingIdx] = enriched;
    } else {
      _records.insert(0, enriched);
    }
    notifyListeners();

    await _saveAndRefresh(enriched, isCreate: true);
  }

  Future<void> updateRecord(ModuleRecord record) async {
    if (record.moduleKey != moduleKey) {
      throw ArgumentError(
        'Cannot update a ${record.moduleKey} record in $moduleKey module!',
      );
    }
    // Status (e.g. A.D. Disposal) is set by the backend on save
    final enriched = record.copyWith(
      stationName: record.stationName.isEmpty ? _stationId : record.stationName,
      createdBy: record.createdBy.isEmpty ? _uid : record.createdBy,
      assignedOfficerUid: record.assignedOfficerUid ??
          (_uid.isNotEmpty ? _uid : record.assignedOfficerUid),
    );

    _deletedIds.remove(enriched.id);

    // Optimistically update local list so UI reflects status change immediately
    final idx = _records.indexWhere((r) => r.id == enriched.id);
    if (idx != -1) {
      _records[idx] = enriched;
    } else {
      _records.insert(0, enriched);
    }
    notifyListeners();

    await _saveAndRefresh(enriched, isCreate: false);
  }

  /// Saves [record] and refetches. If the save fails the record stays in
  /// [_unsynced], so the refetch does not drop it from the list.
  Future<void> _saveAndRefresh(ModuleRecord record,
      {required bool isCreate}) async {
    _unsynced[record.id] = record;
    var saved = false;
    try {
      saved = saveCaseForTest != null
          ? await saveCaseForTest!(record, isCreate)
          : await _caseService.saveCase(record, isCreate: isCreate);
    } catch (e) {
      debugPrint('[$moduleKey] saveCase error: $e');
    }
    if (saved) {
      _unsynced.remove(record.id);
    } else {
      debugPrint('[$moduleKey] saveCase failed for ${record.id}; '
          'keeping local copy');
    }
    await _fetchCases(forceRefresh: true);
  }

  /// Whether [id] has local changes the backend has not confirmed yet.
  bool isUnsynced(String id) => _unsynced.containsKey(id);

  Future<void> deleteRecord(String id) async {
    _deletedIds.add(id);
    _unsynced.remove(id);
    _records.removeWhere((r) => r.id == id);
    notifyListeners();

    try {
      if (deleteCaseForTest != null) {
        await deleteCaseForTest!(id);
      } else {
        await _caseService.deleteCase(id);
      }
    } catch (e) {
      debugPrint('[$moduleKey] deleteCase error: $e');
    }
    await _fetchCases(forceRefresh: true);
  }

  ModuleRecord createRecord({
    required String title,
    required String caseNumber,
    required String description,
    required String complainant,
    required String accused,
    required String location,
    required DateTime incidentDate,
    required String priority,
    required String assignedOfficer,
    String? subCategory,
    Map<String, dynamic>? extraFields,
    String? assignedOfficerUid,
  }) {
    return ModuleRecord(
      id: const Uuid().v4(),
      moduleKey: moduleKey,
      title: title,
      caseNumber: caseNumber,
      description: description,
      complainant: complainant,
      accused: accused,
      location: location,
      incidentDate: incidentDate,
      priority: priority,
      status: 'Open',
      assignedOfficer: assignedOfficer,
      subCategory: subCategory,
      extraFields: extraFields ?? {},
      stationName: _stationId,
      createdBy: _uid,
      assignedOfficerUid: assignedOfficerUid ?? (_uid.isNotEmpty ? _uid : null),
    );
  }
}
