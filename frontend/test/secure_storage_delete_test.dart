import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/services/secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final storage = SecureStorage.instance;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a deleted value does not come back (both saved copies go)', () async {
    await storage.write(key: 'jwt_access_token', value: 'token-1');
    await storage.delete(key: 'jwt_access_token');
    expect(await storage.read(key: 'jwt_access_token'), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('jwt_access_token'), isNull);
    expect(prefs.getString('sec_jwt_access_token'), isNull);
  });

  test('delete all removes both copies of every value', () async {
    await storage.write(key: 'jwt_access_token', value: 'a');
    await storage.write(key: 'jwt_refresh_token', value: 'r');
    await storage.deleteAll();
    expect(await storage.read(key: 'jwt_access_token'), isNull);
    expect(await storage.read(key: 'jwt_refresh_token'), isNull);
  });
}
