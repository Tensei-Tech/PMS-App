import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khakhi_diary/constants/app_constants.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/services/secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A JWT whose payload has [exp] (seconds since 1970).
String _jwt(DateTime exp, {String id = 'x'}) {
  String part(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.'
      '${part({'exp': exp.millisecondsSinceEpoch ~/ 1000, 'jti': id})}.sig';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final storage = SecureStorage.instance;
  final inDays = DateTime.now().add(const Duration(days: 20));
  final oldRefresh = _jwt(inDays, id: 'old-refresh');
  final expiredAccess =
      _jwt(DateTime.now().subtract(const Duration(hours: 2)), id: 'old');

  late int calls;

  Future<void> signedIn({String? refresh}) async {
    await storage.write(
        key: ApiConstants.jwtAccessTokenKey, value: expiredAccess);
    await storage.write(
      key: ApiConstants.jwtRefreshTokenKey,
      value: refresh ?? oldRefresh,
    );
    await ApiService().setAuthToken(expiredAccess);
  }

  void server(http.Response Function(http.Request) reply) {
    ApiService.clientForTesting = MockClient((request) async {
      calls++;
      return reply(request);
    });
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    calls = 0;
    await storage.delete(key: ApiConstants.jwtAccessTokenKey);
    await storage.delete(key: ApiConstants.jwtRefreshTokenKey);
  });

  tearDown(() => ApiService.clientForTesting = null);

  test('saves the new refresh token the server sends', () async {
    await signedIn();
    final newAccess = _jwt(inDays, id: 'new-access');
    final newRefresh = _jwt(inDays, id: 'new-refresh');
    server((request) {
      expect(jsonDecode(request.body), {'refresh': oldRefresh});
      return http.Response(
        jsonEncode({'access': newAccess, 'refresh': newRefresh}),
        200,
      );
    });

    final result = await ApiService().refreshAccessTokenResult();

    expect(result, TokenRefreshResult.refreshed);
    expect(await ApiService().getAuthToken(), newAccess);
    expect(
      await storage.read(key: ApiConstants.jwtRefreshTokenKey),
      newRefresh,
    );
  });

  test('keeps the old refresh token when the server sends none', () async {
    await signedIn();
    server((_) => http.Response(
          jsonEncode({'access': _jwt(inDays, id: 'a2')}),
          200,
        ));
    expect(await ApiService().refreshAccessToken(), isTrue);
    expect(
      await storage.read(key: ApiConstants.jwtRefreshTokenKey),
      oldRefresh,
    );
  });

  test('no internet: the login is kept', () async {
    await signedIn();
    server((_) => throw const SocketException('offline'));

    final result = await ApiService().refreshAccessTokenResult();

    expect(result, TokenRefreshResult.unreachable);
    expect(
      await storage.read(key: ApiConstants.jwtAccessTokenKey),
      expiredAccess,
    );
    expect(
      await storage.read(key: ApiConstants.jwtRefreshTokenKey),
      oldRefresh,
    );
  });

  test('server down or starting (502): the login is kept', () async {
    await signedIn();
    server((_) => http.Response('Bad gateway', 502));
    expect(
      await ApiService().refreshAccessTokenResult(),
      TokenRefreshResult.unreachable,
    );
    expect(
      await storage.read(key: ApiConstants.jwtAccessTokenKey),
      expiredAccess,
    );
  });

  test('the server refuses the refresh token: the login ends', () async {
    await signedIn();
    server((_) => http.Response('{"detail":"Token is invalid"}', 401));
    expect(
      await ApiService().refreshAccessTokenResult(),
      TokenRefreshResult.rejected,
    );
    expect(await storage.read(key: ApiConstants.jwtAccessTokenKey), isNull);
  });

  test('an expired refresh token ends the login without a request', () async {
    await signedIn(
      refresh: _jwt(DateTime.now().subtract(const Duration(days: 1))),
    );
    server((_) => http.Response('{}', 200));
    expect(
      await ApiService().refreshAccessTokenResult(),
      TokenRefreshResult.rejected,
    );
    expect(calls, 0);
  });

  test('two refreshes at once send one request', () async {
    await signedIn();
    server((_) => http.Response(
          jsonEncode({'access': _jwt(inDays, id: 'a3')}),
          200,
        ));
    final results = await Future.wait([
      ApiService().refreshAccessTokenResult(),
      ApiService().refreshAccessTokenResult(),
    ]);
    expect(results, everyElement(TokenRefreshResult.refreshed));
    expect(calls, 1);
  });
}
