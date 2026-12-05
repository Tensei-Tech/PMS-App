import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/widgets/create_sub_admin_dialog.dart';

void main() {
  for (final entry in const [
    (Size(1280, 800), 'Create & Provision Account'),
    (Size(360, 640), 'Create Account'),
  ]) {
    testWidgets(
        'CreateSubAdminDialog fits in one screen on ${entry.$1.width.toInt()}x${entry.$1.height.toInt()}',
        (tester) async {
      final size = entry.$1;
      final submitLabel = entry.$2;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      ApiService.clientForTesting = MockClient(
        (_) async => http.Response('[]', 200,
            headers: {'content-type': 'application/json'}),
      );
      addTearDown(() => ApiService.clientForTesting = null);

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: const MaterialApp(
            home: Scaffold(
              body: CreateSubAdminDialog(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);
      expect(find.text('Create Sub-Admin'), findsOneWidget);
      expect(find.text(submitLabel), findsOneWidget);
      expect(
        tester.getBottomRight(find.text(submitLabel)).dy,
        lessThanOrEqualTo(size.height),
      );
    });
  }
}
