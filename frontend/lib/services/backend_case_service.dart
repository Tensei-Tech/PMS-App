import 'dart:async';
import 'package:flutter/foundation.dart';
import 'api_config.dart';
import 'api_service.dart';

/// Service for managing case records with the Django REST API backend.
class BackendCaseService {
  final ApiService _api = ApiService();

  /// Fetch list of cases with optional filtering
  Future<List<Map<String, dynamic>>?> fetchCases({
    String? stationName,
    String? status,
    String? moduleKey,
    String? assignedOfficerUid,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (stationName != null && stationName.isNotEmpty) {
        queryParams['station_name'] = stationName;
      }
      if (status != null && status.isNotEmpty) {
        queryParams['status'] = status;
      }
      if (moduleKey != null && moduleKey.isNotEmpty) {
        queryParams['module_key'] = moduleKey;
      }
      if (assignedOfficerUid != null && assignedOfficerUid.isNotEmpty) {
        queryParams['assigned_officer_uid'] = assignedOfficerUid;
      }

      final response = await _api.get(
        ApiConfig.cases,
        queryParameters: queryParams,
      );

      if (response.isSuccess) {
        if (response.data is List) {
          return List<Map<String, dynamic>>.from(response.data);
        } else if (response.data is Map &&
            response.data.containsKey('results')) {
          // Paginated response handling
          return List<Map<String, dynamic>>.from(response.data['results']);
        }
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchCases failed: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchCases exception: $e');
      }
    }
    return null;
  }

  /// Fetch cases specifically assigned to the currently authenticated officer
  Future<List<Map<String, dynamic>>?> fetchAssignedCases({
    bool activeOnly = true,
  }) async {
    try {
      final url = '${ApiConfig.cases}assigned-to-me/';
      final response = await _api.get(
        url,
        queryParameters: {'active_only': activeOnly.toString()},
      );

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchAssignedCases exception: $e');
      }
    }
    return null;
  }

  /// Fetch pending cases, optionally filtering by time range and category
  Future<List<Map<String, dynamic>>?> fetchPendingCases({
    String? ioUid,
    String? category,
    String? startDate,
    String? endDate,
    int? pageSize = 1000,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (ioUid != null && ioUid.isNotEmpty) {
        queryParams['io'] = ioUid;
      }
      if (category != null && category.isNotEmpty) {
        queryParams['head'] = category; // 'head' maps to category
      }
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }
      if (pageSize != null) {
        queryParams['page_size'] = pageSize;
      }

      final url = '${ApiConfig.cases}pending/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess) {
        if (response.data is List) {
          return List<Map<String, dynamic>>.from(response.data);
        } else if (response.data is Map &&
            response.data.containsKey('results')) {
          return List<Map<String, dynamic>>.from(response.data['results']);
        }
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchPendingCases error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchPendingCases exception: $e');
      }
    }
    return null;
  }

  /// Fetch IO-wise pending cases
  Future<List<Map<String, dynamic>>?> fetchPendingIOWise({
    String? startDate,
    String? endDate,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }

      final url = '${ApiConfig.cases}pending/io-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchPendingIOWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchPendingIOWise exception: $e');
      }
    }
    return null;
  }

  /// Fetch time-wise grouped pending counts
  Future<List<Map<String, dynamic>>?> fetchPendingTimeWise() async {
    try {
      final url = '${ApiConfig.cases}pending/time-wise/';
      final response = await _api.get(url);
      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchPendingTimeWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchPendingTimeWise exception: $e');
      }
    }
    return null;
  }

  /// Fetch undetected cases, optionally filtering by IO, category, and date range
  Future<List<Map<String, dynamic>>?> fetchUndetectedCases({
    String? ioUid,
    String? category,
    String? startDate,
    String? endDate,
    int? pageSize = 1000,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (ioUid != null && ioUid.isNotEmpty) {
        queryParams['io'] = ioUid;
      }
      if (category != null && category.isNotEmpty) {
        queryParams['category'] = category;
      }
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }
      if (pageSize != null) {
        queryParams['page_size'] = pageSize;
      }

      final url = '${ApiConfig.cases}undetected/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess) {
        if (response.data is List) {
          return List<Map<String, dynamic>>.from(response.data);
        } else if (response.data is Map &&
            response.data.containsKey('results')) {
          return List<Map<String, dynamic>>.from(response.data['results']);
        }
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchUndetectedCases error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchUndetectedCases exception: $e');
      }
    }
    return null;
  }

  /// Fetch IO-wise undetected cases
  Future<List<Map<String, dynamic>>?> fetchUndetectedIOWise({
    String? startDate,
    String? endDate,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }

      final url = '${ApiConfig.cases}undetected/io-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchUndetectedIOWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchUndetectedIOWise exception: $e');
      }
    }
    return null;
  }

  /// Fetch time-wise grouped undetected counts
  Future<List<Map<String, dynamic>>?> fetchUndetectedTimeWise() async {
    try {
      final url = '${ApiConfig.cases}undetected/time-wise/';
      final response = await _api.get(url);
      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchUndetectedTimeWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
            '[BackendCaseService] fetchUndetectedTimeWise exception: $e');
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // ABSCONDED API WRAPPERS
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>?> fetchAbscondedCases({
    String? ioUid,
    String? category,
    String? startDate,
    String? endDate,
    String? status,
    int? pageSize = 1000,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (ioUid != null && ioUid.isNotEmpty) {
        queryParams['io'] = ioUid;
      }
      if (category != null && category.isNotEmpty) {
        queryParams['category'] = category;
      }
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }
      if (status != null && status.isNotEmpty) {
        queryParams['status'] = status;
      }
      if (pageSize != null) {
        queryParams['page_size'] = pageSize;
      }

      final url = '${ApiConfig.cases}absconded/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess) {
        if (response.data is List) {
          return List<Map<String, dynamic>>.from(response.data);
        } else if (response.data is Map &&
            response.data.containsKey('results')) {
          return List<Map<String, dynamic>>.from(response.data['results']);
        }
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchAbscondedCases error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchAbscondedCases exception: $e');
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>?> fetchAbscondedIOWise({
    String? startDate,
    String? endDate,
    String? status,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }
      if (status != null && status.isNotEmpty) {
        queryParams['status'] = status;
      }

      final url = '${ApiConfig.cases}absconded/io-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchAbscondedIOWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchAbscondedIOWise exception: $e');
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>?> fetchAbscondedTimeWise({
    String? status,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (status != null && status.isNotEmpty) {
        queryParams['status'] = status;
      }
      final url = '${ApiConfig.cases}absconded/time-wise/';
      final response = await _api.get(url,
          queryParameters: queryParams.isNotEmpty ? queryParams : null);
      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchAbscondedTimeWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchAbscondedTimeWise exception: $e');
      }
    }
    return null;
  }

  /// Unread case reminders sent to the logged-in officer ("Remind to IO" etc.)
  Future<Map<String, dynamic>> fetchMyCaseReminders() async {
    try {
      // Logged out (polling still running): nothing to fetch
      final token = await _api.getAuthToken();
      if (token == null || token.isEmpty) return {'count': 0, 'results': []};
      final response = await _api.get(ApiConfig.caseReminders);
      if (response.isSuccess && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchMyCaseReminders error: $e');
      }
    }
    return {'count': 0, 'results': []};
  }

  /// Send a supervisory reminder to the IO of a case. Throws with the
  /// server's message when it is not saved.
  Future<void> sendCaseReminder({
    required String caseId,
    required String reminderType,
    String notes = '',
    String caseNumber = '',
    String stationName = '',
    String ioUid = '',
    String ioName = '',
  }) async {
    final res = await _api.post(ApiConfig.caseReminderSend, body: {
      'case_id': caseId,
      'reminder_type': reminderType,
      'notes': notes,
      'case_number': caseNumber,
      'station_name': stationName,
      'io_uid': ioUid,
      'io_name': ioName,
    });
    if (!res.isSuccess) {
      throw Exception(res.errorMessage ?? 'Reminder was not saved');
    }
  }

  /// Dispatch Broadcast / Alert: [type] is 'Alert' or 'Reminder'. Reaches
  /// every officer in the sender's state / district / division / station.
  /// Returns the scope label; throws with the server's message on failure.
  /// Send a broadcast; with [recipientUids] a Station Head's reminder goes
  /// only to those officers of their station.
  Future<String> sendBroadcast({
    required String type,
    required String message,
    List<String>? recipientUids,
  }) async {
    final res = await _api.post(ApiConfig.broadcastSend, body: {
      'type': type,
      'message': message,
      if (recipientUids != null) 'recipient_uids': recipientUids,
    });
    if (!res.isSuccess) {
      throw Exception(res.errorMessage ?? 'Broadcast was not sent');
    }
    final data = res.data;
    return data is Map ? '${data['scope'] ?? ''}' : '';
  }

  /// The active officers and staff of a Station Head's own station, who
  /// Send Reminder can go to (empty for anyone else).
  Future<List<Map<String, dynamic>>> fetchBroadcastRecipients() async {
    final res = await _api.get(ApiConfig.broadcastRecipients);
    if (!res.isSuccess || res.data is! List) {
      throw Exception(res.errorMessage ?? 'Could not load your officers');
    }
    return [
      for (final o in res.data as List)
        if (o is Map) Map<String, dynamic>.from(o)
    ];
  }

  /// Mark the officer's case reminders as read
  Future<void> markCaseRemindersSeen() async {
    try {
      await _api.post(ApiConfig.caseRemindersSeen);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] markCaseRemindersSeen error: $e');
      }
    }
  }

  /// Fetch case-wise disposal records (Paginated)
  Future<Map<String, dynamic>?> fetchDisposalCases({
    String? ioUid,
    String? startDate,
    String? endDate,
    int? page,
    int? pageSize,
    String? station,
    String? district,
    String? crimeType,
    String? search,
    int? groupId,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (groupId != null) {
        queryParams['group_id'] = groupId;
      }
      if (ioUid != null && ioUid.isNotEmpty) {
        queryParams['io_uid'] = ioUid;
      }
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }
      if (page != null) queryParams['page'] = page;
      if (pageSize != null) queryParams['page_size'] = pageSize;
      if (station != null && station.isNotEmpty) {
        queryParams['station'] = station;
      }
      if (district != null && district.isNotEmpty) {
        queryParams['district'] = district;
      }
      if (crimeType != null && crimeType.isNotEmpty) {
        queryParams['crime_type'] = crimeType;
      }
      if (search != null && search.isNotEmpty) {
        queryParams['search'] = search;
      }

      final url = '${ApiConfig.cases}disposal/case-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess) {
        if (response.data is Map && response.data.containsKey('results')) {
          return Map<String, dynamic>.from(response.data);
        } else if (response.data is List) {
          return {
            'results': List<Map<String, dynamic>>.from(response.data),
            'count': (response.data as List).length
          };
        }
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchDisposalCases error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchDisposalCases exception: $e');
      }
    }
    return null;
  }

  /// Fetch IO-wise disposal cases
  Future<List<Map<String, dynamic>>?> fetchDisposalIOWise({
    String? startDate,
    String? endDate,
    int? groupId,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (groupId != null) {
        queryParams['group_id'] = groupId;
      }
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }

      final url = '${ApiConfig.cases}disposal/designation-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchDisposalIOWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchDisposalIOWise exception: $e');
      }
    }
    return null;
  }

  /// Fetch time-wise grouped disposal counts
  Future<List<Map<String, dynamic>>?> fetchDisposalTimeWise({
    int? groupId,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (groupId != null) {
        queryParams['group_id'] = groupId;
      }
      final url = '${ApiConfig.cases}disposal/time-wise/';
      final response = await _api.get(
        url,
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      );
      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchDisposalTimeWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchDisposalTimeWise exception: $e');
      }
    }
    return null;
  }

  /// Fetch Crime-Type-wise grouped disposal counts
  Future<List<Map<String, dynamic>>?> fetchDisposalCrimeTypeWise({
    int? groupId,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (groupId != null) {
        queryParams['group_id'] = groupId;
      }
      final url = '${ApiConfig.cases}disposal/crime-type-wise/';
      final response = await _api.get(
        url,
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      );
      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchDisposalCrimeTypeWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
            '[BackendCaseService] fetchDisposalCrimeTypeWise exception: $e');
      }
    }
    return null;
  }

  /// Fetch a single case record by ID
  Future<Map<String, dynamic>?> fetchCaseById(String id) async {
    try {
      final url = '${ApiConfig.cases}$id/';
      final response = await _api.get(url);

      if (response.isSuccess && response.data is Map<String, dynamic>) {
        return response.data;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchCaseById exception: $e');
      }
    }
    return null;
  }

  /// Create a new case record on backend
  Future<Map<String, dynamic>?> createCase(
    Map<String, dynamic> caseData,
  ) async {
    try {
      final response = await _api.post(ApiConfig.cases, body: caseData);

      if (response.isSuccess && response.data is Map<String, dynamic>) {
        return response.data;
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] createCase error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] createCase exception: $e');
      }
    }
    return null;
  }

  /// Update an existing case record on backend
  Future<Map<String, dynamic>?> updateCase(
    String id,
    Map<String, dynamic> caseData,
  ) async {
    try {
      final url = '${ApiConfig.cases}$id/';
      final response = await _api.patch(url, body: caseData);

      if (response.isSuccess && response.data is Map<String, dynamic>) {
        return response.data;
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] updateCase error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] updateCase exception: $e');
      }
    }
    return null;
  }

  /// Delete a case record on backend
  Future<bool> deleteCase(String id) async {
    try {
      final url = '${ApiConfig.cases}$id/';
      final response = await _api.delete(url);
      return response.isSuccess;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] deleteCase exception: $e');
      }
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // DETECTED API WRAPPERS
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>?> fetchDetectedCases({
    String? ioUid,
    String? startDate,
    String? endDate,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (ioUid != null && ioUid.isNotEmpty) queryParams['io'] = ioUid;
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }

      final url = '${ApiConfig.cases}detected/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess) {
        if (response.data is List) {
          return List<Map<String, dynamic>>.from(response.data);
        } else if (response.data is Map &&
            response.data.containsKey('results')) {
          return List<Map<String, dynamic>>.from(response.data['results']);
        }
      } else {
        if (kDebugMode) {
          debugPrint(
              '[BackendCaseService] fetchDetectedCases error: ${response.errorMessage}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchDetectedCases exception: $e');
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>?> fetchDetectedIOWise({
    String? startDate,
    String? endDate,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }

      final url = '${ApiConfig.cases}detected/io-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
              '[BackendCaseService] fetchDetectedIOWise error: ${response.errorMessage}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchDetectedIOWise exception: $e');
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>?> fetchDetectedTimeWise() async {
    try {
      final url = '${ApiConfig.cases}detected/time-wise/';
      final response = await _api.get(url);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
              '[BackendCaseService] fetchDetectedTimeWise error: ${response.errorMessage}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchDetectedTimeWise exception: $e');
      }
    }
    return null;
  }

  // ARRESTED API WRAPPERS
  Future<List<Map<String, dynamic>>?> fetchArrestedCases({
    String? ioUid,
    String? startDate,
    String? endDate,
    int? pageSize = 1000,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (ioUid != null && ioUid.isNotEmpty) {
        queryParams['io'] = ioUid;
      }
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }
      if (pageSize != null) {
        queryParams['page_size'] = pageSize;
      }

      final url = '${ApiConfig.cases}arrested/case-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess) {
        if (response.data is List) {
          return List<Map<String, dynamic>>.from(response.data);
        } else if (response.data is Map &&
            response.data.containsKey('results')) {
          return List<Map<String, dynamic>>.from(response.data['results']);
        }
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchArrestedCases error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchArrestedCases exception: $e');
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>?> fetchArrestedIOWise({
    String? startDate,
    String? endDate,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }

      final url = '${ApiConfig.cases}arrested/io-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchArrestedIOWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchArrestedIOWise exception: $e');
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>?> fetchArrestedTimeWise() async {
    try {
      final url = '${ApiConfig.cases}arrested/time-wise/';
      final response = await _api.get(url);
      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchArrestedTimeWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchArrestedTimeWise exception: $e');
      }
    }
    return null;
  }

  // ==========================================
  // Repeat Offender Endpoints
  // ==========================================

  /// Fetch Repeat Offender records (Paginated or Full)
  Future<List<Map<String, dynamic>>?> fetchRepeatOffenderCases({
    String? io,
    String? startDate,
    String? endDate,
    int? pageSize = 1000,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (io != null && io.isNotEmpty) {
        queryParams['io'] = io;
      }
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }
      if (pageSize != null) {
        queryParams['page_size'] = pageSize;
      }

      final url = '${ApiConfig.cases}repeat-offender/case-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess) {
        if (response.data is List) {
          return List<Map<String, dynamic>>.from(response.data);
        } else if (response.data is Map &&
            response.data.containsKey('results')) {
          return List<Map<String, dynamic>>.from(response.data['results']);
        }
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchRepeatOffenderCases error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
            '[BackendCaseService] fetchRepeatOffenderCases exception: $e');
      }
    }
    return null;
  }

  /// Fetch IO-wise Repeat Offender counts
  Future<List<Map<String, dynamic>>?> fetchRepeatOffenderIOWise({
    String? startDate,
    String? endDate,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }

      final url = '${ApiConfig.cases}repeat-offender/io-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchRepeatOffenderIOWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
            '[BackendCaseService] fetchRepeatOffenderIOWise exception: $e');
      }
    }
    return null;
  }

  /// Fetch Time-wise Repeat Offender counts
  Future<List<Map<String, dynamic>>?> fetchRepeatOffenderTimeWise() async {
    try {
      final url = '${ApiConfig.cases}repeat-offender/time-wise/';
      final response = await _api.get(url);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchRepeatOffenderTimeWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
            '[BackendCaseService] fetchRepeatOffenderTimeWise exception: $e');
      }
    }
    return null;
  }

  /// Fetch Juvenile cases (Case Wise)
  Future<List<Map<String, dynamic>>?> fetchJuvenileCases({
    String? ioUid,
    String? category,
    String? startDate,
    String? endDate,
    int? pageSize = 1000,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (ioUid != null && ioUid.isNotEmpty) {
        queryParams['io'] = ioUid;
      }
      if (category != null && category.isNotEmpty) {
        queryParams['head'] = category;
      }
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }
      if (pageSize != null) {
        queryParams['page_size'] = pageSize;
      }

      final url = '${ApiConfig.cases}juvenile/case-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess) {
        if (response.data is List) {
          return List<Map<String, dynamic>>.from(response.data);
        } else if (response.data is Map &&
            response.data.containsKey('results')) {
          return List<Map<String, dynamic>>.from(response.data['results']);
        }
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchJuvenileCases error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchJuvenileCases exception: $e');
      }
    }
    return null;
  }

  /// Fetch IO-wise Juvenile counts
  Future<List<Map<String, dynamic>>?> fetchJuvenileIOWise({
    String? startDate,
    String? endDate,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }

      final url = '${ApiConfig.cases}juvenile/io-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchJuvenileIOWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchJuvenileIOWise exception: $e');
      }
    }
    return null;
  }

  /// Fetch Time-wise Juvenile counts
  Future<List<Map<String, dynamic>>?> fetchJuvenileTimeWise() async {
    try {
      final url = '${ApiConfig.cases}juvenile/time-wise/';
      final response = await _api.get(url);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchJuvenileTimeWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchJuvenileTimeWise exception: $e');
      }
    }
    return null;
  }

  /// Fetch NAFIS cases (Case Wise)
  Future<List<Map<String, dynamic>>?> fetchNAFISCases({
    String? ioUid,
    String? category,
    String? startDate,
    String? endDate,
    int? pageSize = 1000,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (ioUid != null && ioUid.isNotEmpty) {
        queryParams['io'] = ioUid;
      }
      if (category != null && category.isNotEmpty) {
        queryParams['head'] = category;
      }
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }
      if (pageSize != null) {
        queryParams['page_size'] = pageSize;
      }

      final url = '${ApiConfig.cases}nafis/case-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess) {
        if (response.data is List) {
          return List<Map<String, dynamic>>.from(response.data);
        } else if (response.data is Map &&
            response.data.containsKey('results')) {
          return List<Map<String, dynamic>>.from(response.data['results']);
        }
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchNAFISCases error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchNAFISCases exception: $e');
      }
    }
    return null;
  }

  /// Fetch Fingerprint cases (Case Wise)
  Future<List<Map<String, dynamic>>?> fetchFingerprintCases({
    String? ioUid,
    String? category,
    String? startDate,
    String? endDate,
    int? pageSize = 1000,
  }) async {
    return fetchNAFISCases(
      ioUid: ioUid,
      category: category,
      startDate: startDate,
      endDate: endDate,
      pageSize: pageSize,
    );
  }

  /// Trigger Remind to IO action for a NAFIS case
  Future<bool> sendNafisReminderToIO(String caseId) async {
    try {
      final url = '${ApiConfig.cases}nafis/cases/$caseId/action/';
      final response = await _api.post(url, body: {});
      return response.isSuccess;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] sendNafisReminderToIO exception: $e');
      }
      return false;
    }
  }

  /// Trigger Remind to IO action for a Disposed case with missing CC/ST No.
  Future<bool> sendDisposalReminderToIO(String caseId) async {
    try {
      final url = '${ApiConfig.cases}disposal/$caseId/remind/';
      final response = await _api.post(url, body: {});
      return response.isSuccess;
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
            '[BackendCaseService] sendDisposalReminderToIO exception: $e');
      }
      return false;
    }
  }

  /// Fetch IO-wise NAFIS counts
  Future<List<Map<String, dynamic>>?> fetchNAFISIOWise({
    String? startDate,
    String? endDate,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }

      final url = '${ApiConfig.cases}nafis/io-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchNAFISIOWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchNAFISIOWise exception: $e');
      }
    }
    return null;
  }

  /// Fetch Time-wise NAFIS counts
  Future<List<Map<String, dynamic>>?> fetchNAFISTimeWise() async {
    try {
      final url = '${ApiConfig.cases}nafis/time-wise/';
      final response = await _api.get(url);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
            '[BackendCaseService] fetchNAFISTimeWise error: ${response.errorMessage}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchNAFISTimeWise exception: $e');
      }
    }
    return null;
  }

  // VICTIM & ACT REFERENCE API WRAPPERS (FROM TEAM)
  // VICTIM API WRAPPERS
  Future<List<Map<String, dynamic>>?> fetchVictimCases({
    String? category,
    String? startDate,
    String? endDate,
    String? victimFilter,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (category != null && category.isNotEmpty) {
        queryParams['category'] = category;
      }
      if (startDate != null && startDate.isNotEmpty) {
        queryParams['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        queryParams['end_date'] = endDate;
      }
      if (victimFilter != null &&
          victimFilter.isNotEmpty &&
          victimFilter != 'all') {
        queryParams['victim_filter'] = victimFilter;
      }

      final url = '${ApiConfig.cases}victim/case-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess) {
        if (response.data is List) {
          return List<Map<String, dynamic>>.from(response.data);
        } else if (response.data is Map &&
            response.data.containsKey('results')) {
          return List<Map<String, dynamic>>.from(response.data['results']);
        }
      } else {
        if (kDebugMode) {
          debugPrint(
              '[BackendCaseService] fetchVictimCases error: ${response.errorMessage}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchVictimCases exception: $e');
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>?> fetchVictimTimeWise({
    String? victimFilter,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (victimFilter != null &&
          victimFilter.isNotEmpty &&
          victimFilter != 'all') {
        queryParams['victim_filter'] = victimFilter;
      }
      final url = '${ApiConfig.cases}victim/time-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
              '[BackendCaseService] fetchVictimTimeWise error: ${response.errorMessage}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchVictimTimeWise exception: $e');
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>?> fetchVictimIOWise({
    String? victimFilter,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (victimFilter != null &&
          victimFilter.isNotEmpty &&
          victimFilter != 'all') {
        queryParams['victim_filter'] = victimFilter;
      }
      final url = '${ApiConfig.cases}victim/io-wise/';
      final response = await _api.get(url, queryParameters: queryParams);

      if (response.isSuccess && response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
              '[BackendCaseService] fetchVictimIOWise error: ${response.errorMessage}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchVictimIOWise exception: $e');
      }
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchVictimStats() async {
    try {
      final url = '${ApiConfig.cases}victim/stats/';
      final response = await _api.get(url);

      if (response.isSuccess && response.data is Map) {
        return Map<String, dynamic>.from(response.data);
      } else {
        if (kDebugMode) {
          debugPrint(
              '[BackendCaseService] fetchVictimStats error: ${response.errorMessage}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchVictimStats exception: $e');
      }
    }
    return null;
  }

  // Reference Data Endpoints for Acts & Charges
  static Map<String, Map<String, dynamic>>? _cachedActDataMap;
  static Future<Map<String, Map<String, dynamic>>?>? _fetchActDataFuture;

  /// Fast synchronous access to cached acts and sections map
  static Map<String, Map<String, dynamic>> get cachedActData =>
      _cachedActDataMap ?? const {};

  Future<Map<String, Map<String, dynamic>>?> fetchActDataMap({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedActDataMap != null &&
        _cachedActDataMap!.isNotEmpty) {
      return _cachedActDataMap;
    }
    if (_fetchActDataFuture != null) {
      return await _fetchActDataFuture!;
    }

    final completer = Completer<Map<String, Map<String, dynamic>>?>();
    _fetchActDataFuture = completer.future;

    try {
      final actsResponse = await _api.get(ApiConfig.acts);
      final sectionsResponse = await _api.get(ApiConfig.actSections);

      if (actsResponse.isSuccess && sectionsResponse.isSuccess) {
        final actsList =
            List<Map<String, dynamic>>.from(actsResponse.data ?? []);
        final sectionsList =
            List<Map<String, dynamic>>.from(sectionsResponse.data ?? []);

        final Map<String, Map<String, dynamic>> actData = {};

        // 1. Group acts by act_code
        for (var act in actsList) {
          final code = act['act_code']?.toString() ??
              act['act_name']?.toString() ??
              'OTHER';
          if (!actData.containsKey(code)) {
            actData[code] = {
              'label': act['act_name'] ?? code,
              'hint': 'Dynamically loaded from database',
              'sections': <Map<String, dynamic>>[],
              '_act_id': act['act_id'],
            };
          }
        }

        // 2. Add sections to their respective acts
        for (var sec in sectionsList) {
          final actId = sec['act_id'];
          final secNum = sec['section_number']?.toString() ?? '';
          final secTitle = sec['section_title']?.toString() ?? '';

          String? targetCode;
          for (var entry in actData.entries) {
            if (entry.value['_act_id'] == actId) {
              targetCode = entry.key;
              break;
            }
          }

          if (targetCode != null) {
            final list =
                actData[targetCode]!['sections'] as List<Map<String, dynamic>>;
            list.add({
              'val': secNum,
              'label': sec['display_name'] ?? '$secNum - $secTitle',
              'cat': '${targetCode}_C${list.length + 1}',
            });
          }
        }
        _cachedActDataMap = actData;
        completer.complete(actData);
        return actData;
      } else {
        completer.complete(null);
        return null;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BackendCaseService] fetchActDataMap exception: $e');
      }
      completer.complete(null);
      return null;
    } finally {
      _fetchActDataFuture = null;
    }
  }
}
