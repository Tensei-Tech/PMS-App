import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../constants/app_constants.dart';
import 'api_config.dart';
import 'connectivity/connectivity_service.dart';
import 'secure_storage.dart';

/// Response wrapper for API calls
class ApiResponse {
  final bool isSuccess;
  final int statusCode;
  final dynamic data;
  final String? errorMessage;

  ApiResponse({
    required this.isSuccess,
    required this.statusCode,
    this.data,
    this.errorMessage,
  });

  factory ApiResponse.success(dynamic data, {int statusCode = 200}) {
    return ApiResponse(isSuccess: true, statusCode: statusCode, data: data);
  }

  factory ApiResponse.error(String message, {int statusCode = 500}) {
    return ApiResponse(
      isSuccess: false,
      statusCode: statusCode,
      errorMessage: message,
    );
  }
}

/// What happened when the app asked the server for a new access token.
enum TokenRefreshResult {
  /// A new access token (and, when the server sends one, a new refresh token)
  /// is saved.
  refreshed,

  /// The server said no: the login is over (refresh token expired, revoked or
  /// missing). The user must log in again.
  rejected,

  /// The server could not be reached (no internet, timeout, server down or
  /// starting). The login is kept; it is tried again when the app is online.
  unreachable,
}

/// Core API Service handling HTTP operations for Django REST framework.
class ApiService {
  static final ApiService _instance = ApiService._internal();

  factory ApiService() => _instance;

  ApiService._internal();

  final _secureStorage = SecureStorage.instance;
  static String? _cachedAuthToken;
  static Future<TokenRefreshResult>? _refreshFuture;

  /// Optional HTTP client for unit and widget testing
  @visibleForTesting
  static http.Client? clientForTesting;

  /// Returns true if a test HTTP client has been set for testing
  static bool get isTestEnvironment => clientForTesting != null;

  /// Active HTTP client (test client if injected, otherwise default client)
  static http.Client get activeHttpClient => clientForTesting ?? http.Client();

  /// Explicitly set the active JWT token in-memory and in secure storage
  Future<void> setAuthToken(String token) async {
    _cachedAuthToken = token;
    await _secureStorage.write(
      key: ApiConstants.jwtAccessTokenKey,
      value: token,
    );
  }

  /// Explicitly clear the active JWT token
  Future<void> clearAuthToken() async {
    _cachedAuthToken = null;
    await _secureStorage.delete(key: ApiConstants.jwtAccessTokenKey);
  }

  /// Retrieve active Auth token (backend JWT token)
  Future<String?> getAuthToken() async {
    return _getAuthToken();
  }

  /// Check if a JWT token is expired based on its 'exp' claim
  bool isTokenExpired(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return false;
      String payload = parts[1];
      switch (payload.length % 4) {
        case 2:
          payload += '==';
          break;
        case 3:
          payload += '=';
          break;
      }
      final decoded = utf8.decode(base64Url.decode(payload));
      final data = json.decode(decoded) as Map<String, dynamic>;
      if (!data.containsKey('exp')) return false;
      final exp = data['exp'] as num;
      final nowSec = DateTime.now().millisecondsSinceEpoch / 1000;
      return nowSec >= exp;
    } catch (_) {
      return false;
    }
  }

  /// Refresh access token using stored refresh token with single-flight mutex
  /// deduplication. True when a new access token was saved.
  Future<bool> refreshAccessToken() async =>
      await refreshAccessTokenResult() == TokenRefreshResult.refreshed;

  /// Asks the server for a new access token with the saved refresh token.
  ///
  /// The server sends a new refresh token too (it rotates them); it is saved,
  /// so an officer who opens the app at least once every 30 days stays logged
  /// in. Only a refusal from the server ends the login: without internet, or
  /// while the server is down, the saved login is kept.
  Future<TokenRefreshResult> refreshAccessTokenResult() async {
    if (_refreshFuture != null) {
      return await _refreshFuture!;
    }

    final completer = Completer<TokenRefreshResult>();
    _refreshFuture = completer.future;

    Future<TokenRefreshResult> finish(TokenRefreshResult result) async {
      if (result == TokenRefreshResult.rejected) {
        await clearAuthToken();
      }
      completer.complete(result);
      return result;
    }

    try {
      final refreshToken = await _secureStorage.read(
        key: ApiConstants.jwtRefreshTokenKey,
      );
      if (refreshToken == null ||
          refreshToken.isEmpty ||
          isTokenExpired(refreshToken)) {
        return await finish(TokenRefreshResult.rejected);
      }

      final client = activeHttpClient;
      final http.Response response;
      try {
        response = await client
            .post(
              Uri.parse(ApiConfig.authTokenRefresh),
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
              body: jsonEncode({'refresh': refreshToken}),
            )
            .timeout(ApiConstants.receiveTimeout);
      } finally {
        if (clientForTesting == null) client.close();
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final newAccessToken = data is Map ? data['access']?.toString() : null;
        if (newAccessToken != null && newAccessToken.isNotEmpty) {
          await setAuthToken(newAccessToken);
          final newRefreshToken = data['refresh']?.toString();
          if (newRefreshToken != null && newRefreshToken.isNotEmpty) {
            await _secureStorage.write(
              key: ApiConstants.jwtRefreshTokenKey,
              value: newRefreshToken,
            );
          }
          if (kDebugMode) {
            debugPrint('[ApiService] JWT Access Token refreshed successfully.');
          }
          return await finish(TokenRefreshResult.refreshed);
        }
        return await finish(TokenRefreshResult.rejected);
      }
      // 400/401/403: the refresh token was refused. Anything else (server
      // error, Render starting up, rate limit) is not the user's fault.
      if (response.statusCode >= 400 &&
          response.statusCode < 500 &&
          response.statusCode != 408 &&
          response.statusCode != 429) {
        return await finish(TokenRefreshResult.rejected);
      }
      return await finish(TokenRefreshResult.unreachable);
    } catch (e) {
      // No internet, DNS failure, timeout: keep the login.
      if (kDebugMode) debugPrint('[ApiService] Token refresh error: $e');
      return await finish(TokenRefreshResult.unreachable);
    } finally {
      _refreshFuture = null;
    }
  }

  /// Retrieve active Auth token (backend JWT token), refreshing if expired
  Future<String?> _getAuthToken() async {
    String? token = _cachedAuthToken;
    if (token == null || token.isEmpty) {
      try {
        token = await _secureStorage.read(key: ApiConstants.jwtAccessTokenKey);
        if (token != null && token.isNotEmpty) {
          _cachedAuthToken = token;
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[ApiService] Error retrieving auth token: $e');
        }
      }
    }

    if (token != null && token.isNotEmpty) {
      if (isTokenExpired(token)) {
        if (kDebugMode) {
          debugPrint(
            '[ApiService] Access token expired, attempting refresh...',
          );
        }
        final refreshed = await refreshAccessToken();
        if (refreshed) {
          return _cachedAuthToken;
        } else {
          return null;
        }
      }
      return token;
    }
    return null;
  }

  /// Helper to build standard HTTP headers
  Future<Map<String, String>> _buildHeaders({
    Map<String, String>? customHeaders,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    final token = await _getAuthToken();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    if (customHeaders != null) {
      headers.addAll(customHeaders);
    }

    return headers;
  }

  /// Perform a GET request
  Future<ApiResponse> get(
    String url, {
    Map<String, String>? headers,
    Map<String, dynamic>? queryParameters,
    bool isRetry = false,
    Duration? timeout,
  }) async {
    Uri uri = Uri.parse(url);
    if (queryParameters != null && queryParameters.isNotEmpty) {
      uri = uri.replace(
        queryParameters: queryParameters.map(
          (k, v) => MapEntry(k, v.toString()),
        ),
      );
    }

    int attempt = 0;
    while (attempt <= 1) {
      try {
        final requestHeaders = await _buildHeaders(customHeaders: headers);
        final client = clientForTesting;
        final response = await (client != null
                ? client.get(uri, headers: requestHeaders)
                : http.get(uri, headers: requestHeaders))
            .timeout(timeout ?? ApiConstants.receiveTimeout);

        final apiRes = _processResponse(response);
        if (apiRes.statusCode == 401 && !isRetry) {
          final refreshed = await refreshAccessToken();
          if (refreshed) {
            return await get(
              url,
              headers: headers,
              queryParameters: queryParameters,
              isRetry: true,
              timeout: timeout,
            );
          }
        }
        // Do NOT retry on 500, 429, or other HTTP error codes
        return apiRes;
      } on SocketException {
        attempt++;
        if (attempt > 1) {
          ConnectivityService().reportConnectionStatus(false);
          return ApiResponse.error(
            'No Internet connection or server unavailable.',
            statusCode: 503,
          );
        }
        await Future.delayed(Duration(milliseconds: 300 * attempt));
      } on http.ClientException catch (e) {
        attempt++;
        if (attempt > 1) {
          return ApiResponse.error(
            'Network client error: ${e.message}',
            statusCode: 500,
          );
        }
        await Future.delayed(Duration(milliseconds: 300 * attempt));
      } on TimeoutException {
        return ApiResponse.error(
          'The server is taking too long to respond. Please tap Retry.',
          statusCode: 504,
        );
      } catch (e) {
        return ApiResponse.error('Unexpected error: $e', statusCode: 500);
      }
    }
    return ApiResponse.error('Request failed.', statusCode: 500);
  }

  /// Perform a POST request
  Future<ApiResponse> post(
    String url, {
    Map<String, String>? headers,
    dynamic body,
    dynamic data,
    bool isRetry = false,
  }) async {
    final uri = Uri.parse(url);
    final rawBody = data ?? body;
    final encodedBody = rawBody != null ? jsonEncode(rawBody) : null;

    int attempt = 0;
    while (attempt <= 1) {
      try {
        final requestHeaders = await _buildHeaders(customHeaders: headers);
        final client = clientForTesting;
        final response = await (client != null
                ? client.post(uri, headers: requestHeaders, body: encodedBody)
                : http.post(uri, headers: requestHeaders, body: encodedBody))
            .timeout(ApiConstants.receiveTimeout);

        final apiRes = _processResponse(response);
        if (apiRes.statusCode == 401 && !isRetry) {
          final refreshed = await refreshAccessToken();
          if (refreshed) {
            return await post(
              url,
              headers: headers,
              body: body,
              data: data,
              isRetry: true,
            );
          }
        }
        // Do NOT retry on 500, 429, or other HTTP error codes
        return apiRes;
      } on SocketException {
        attempt++;
        if (attempt > 1) {
          ConnectivityService().reportConnectionStatus(false);
          return ApiResponse.error(
            'No Internet connection or server unavailable.',
            statusCode: 503,
          );
        }
        await Future.delayed(Duration(milliseconds: 300 * attempt));
      } catch (e) {
        return ApiResponse.error('Unexpected error: $e', statusCode: 500);
      }
    }
    return ApiResponse.error('Request failed.', statusCode: 500);
  }

  /// Perform a PUT request
  Future<ApiResponse> put(
    String url, {
    Map<String, String>? headers,
    dynamic body,
    dynamic data,
  }) async {
    try {
      final uri = Uri.parse(url);
      final requestHeaders = await _buildHeaders(customHeaders: headers);
      final rawBody = data ?? body;
      final encodedBody = rawBody != null ? jsonEncode(rawBody) : null;

      final client = clientForTesting;
      final response = await (client != null
              ? client.put(uri, headers: requestHeaders, body: encodedBody)
              : http.put(uri, headers: requestHeaders, body: encodedBody))
          .timeout(ApiConstants.receiveTimeout);

      return _processResponse(response);
    } on SocketException {
      ConnectivityService().reportConnectionStatus(false);
      return ApiResponse.error(
        'No Internet connection or server unavailable.',
        statusCode: 503,
      );
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e', statusCode: 500);
    }
  }

  /// Perform a PATCH request
  Future<ApiResponse> patch(
    String url, {
    Map<String, String>? headers,
    dynamic body,
    dynamic data,
  }) async {
    try {
      final uri = Uri.parse(url);
      final requestHeaders = await _buildHeaders(customHeaders: headers);
      final rawBody = data ?? body;
      final encodedBody = rawBody != null ? jsonEncode(rawBody) : null;

      final client = clientForTesting;
      final response = await (client != null
              ? client.patch(uri, headers: requestHeaders, body: encodedBody)
              : http.patch(uri, headers: requestHeaders, body: encodedBody))
          .timeout(ApiConstants.receiveTimeout);

      return _processResponse(response);
    } on SocketException {
      return ApiResponse.error(
        'No Internet connection or server unavailable.',
        statusCode: 503,
      );
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e', statusCode: 500);
    }
  }

  /// Perform a DELETE request
  Future<ApiResponse> delete(String url, {Map<String, String>? headers}) async {
    try {
      final uri = Uri.parse(url);
      final requestHeaders = await _buildHeaders(customHeaders: headers);

      final client = clientForTesting;
      final response = await (client != null
              ? client.delete(uri, headers: requestHeaders)
              : http.delete(uri, headers: requestHeaders))
          .timeout(ApiConstants.receiveTimeout);

      return _processResponse(response);
    } on SocketException {
      return ApiResponse.error(
        'No Internet connection or server unavailable.',
        statusCode: 503,
      );
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e', statusCode: 500);
    }
  }

  /// Fetch pending officer registration approval requests from PostgreSQL backend
  Future<ApiResponse> getPendingOfficerApprovals() async {
    return await get(ApiConfig.authPendingApprovals);
  }

  /// Approve or Reject an officer's registration in PostgreSQL backend
  Future<ApiResponse> approveOrRejectOfficer(
    String uid, {
    required String action,
  }) async {
    return await post(
      ApiConfig.authApproveRegistration(uid),
      body: {'action': action},
    );
  }

  /// Change officer password in PostgreSQL backend database
  Future<ApiResponse> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    return await post(
      ApiConfig.authChangePassword,
      body: {'old_password': oldPassword, 'new_password': newPassword},
    );
  }

  /// Fetch dynamic Police Rank and Capability configurations from PostgreSQL
  Future<ApiResponse> getMasterRankConfigs() async {
    return await get('${ApiConfig.baseUrl}/master/hierarchy/rank-configs/');
  }

  /// Check connectivity and health of Django backend API
  Future<bool> checkHealth() async {
    try {
      final response = await get(ApiConfig.baseUrl);
      // Even 404 or 401 means server is up and listening
      return response.statusCode != 503 && response.statusCode != 0;
    } catch (_) {
      return false;
    }
  }

  /// Process HTTP response into ApiResponse model
  ApiResponse _processResponse(http.Response response) {
    dynamic bodyData;
    if (response.body.isNotEmpty) {
      try {
        bodyData = jsonDecode(response.body);
      } catch (_) {
        bodyData = response.body;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      ConnectivityService().reportApiSuccess();
      return ApiResponse.success(bodyData, statusCode: response.statusCode);
    } else {
      String message = 'HTTP Error ${response.statusCode}';
      if (bodyData is Map && bodyData.containsKey('detail')) {
        message = bodyData['detail'].toString();
      } else if (bodyData is Map && bodyData.containsKey('error')) {
        message = bodyData['error'].toString();
      } else if (bodyData is Map && bodyData.containsKey('message')) {
        message = bodyData['message'].toString();
      } else if (bodyData is Map && bodyData.isNotEmpty) {
        // Field errors, e.g. {"case_number": ["CR number 12 is already used
        // in Murder. ..."]}: show the first message.
        final first = bodyData['non_field_errors'] ?? bodyData.values.first;
        final text = first is List && first.isNotEmpty ? first.first : first;
        if (text != null && text.toString().trim().isNotEmpty) {
          message = text.toString();
        }
      } else if (bodyData is String && bodyData.isNotEmpty) {
        final trimmed = bodyData.trim();
        if (trimmed.startsWith('<') || trimmed.length > 250) {
          message =
              'Server Error (${response.statusCode}): Unexpected response';
        } else {
          message = trimmed;
        }
      }
      return ApiResponse.error(message, statusCode: response.statusCode);
    }
  }
}
