import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/screens/state_audit_log_screen.dart';
import 'package:khakhi_diary/services/api_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => ApiService().setAuthToken('test-token'));

  for (final size in const [Size(1280, 800), Size(360, 640)]) {
    testWidgets(
        'Audit Event Details dialog is compact on ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final payload = jsonEncode([
        {
          'event': 'action_taken_on_case',
          'category': 'case',
          'user_name': 'DGP Maharashtra',
          'user_role': 'state_super_admin',
          'user_email': '',
          'station_name': 'Maharashtra Police HQ',
          'district_name': '',
          'ip_address': '',
          'created_at': '2026-12-04T18:33:39.960898+05:30',
          'action_details': 'Preventive Reminder sent to IO for case 45',
        }
      ]);

      ApiService.clientForTesting = MockClient(
        (_) async => http.Response(
          payload,
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      addTearDown(() => ApiService.clientForTesting = null);

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: const MaterialApp(
            home: StateAuditLogScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Action Taken On Case'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Audit Event Details'), findsOneWidget);
      expect(find.text('Email'), findsNothing);
      expect(find.text('IP Address'), findsNothing);
      expect(find.text('2026-12-04T18:33:39.960898+05:30'), findsNothing);

      final dialogSurface = find
          .descendant(
            of: find.byType(Dialog),
            matching: find.byType(Material),
          )
          .first;
      final dialogSize = tester.getSize(dialogSurface);
      expect(dialogSize.width, lessThanOrEqualTo(420.0));
      expect(dialogSize.height, lessThanOrEqualTo(size.height));
      expect(
        tester.getBottomRight(find.text('Close')).dy,
        lessThanOrEqualTo(size.height),
      );
    });
  }

  testWidgets(
      'Selected filter pill centers itself on mobile so adjacent pills appear',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    ApiService.clientForTesting = MockClient(
      (_) async => http.Response(
        '[]',
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(() => ApiService.clientForTesting = null);

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        child: const MaterialApp(
          home: StateAuditLogScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final authBeforeX = tester.getCenter(find.text('Auth & Login')).dx;
    await tester.tap(find.text('Auth & Login'));
    await tester.pumpAndSettle();

    final authAfterX = tester.getCenter(find.text('Auth & Login')).dx;
    expect(authAfterX, lessThan(authBeforeX));
    expect((authAfterX - 180.0).abs(), lessThan(45.0));
    expect(tester.getTopLeft(find.text('Admin Grants')).dx, lessThan(348.0));

    final adminPos = tester.getTopLeft(find.text('Admin Grants'));
    final adminCenterY = tester.getCenter(find.text('Admin Grants')).dy;
    await tester.tapAt(Offset(adminPos.dx + 12, adminCenterY));
    await tester.pumpAndSettle();

    final adminAfterX = tester.getCenter(find.text('Admin Grants')).dx;
    expect((adminAfterX - 180.0).abs(), lessThan(45.0));
    expect(tester.getTopLeft(find.text('Case Activity')).dx, lessThan(348.0));
  });
}
