import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/screens/admin_panel_screen.dart';
import 'package:khakhi_diary/services/api_service.dart';

void main() {
  for (final size in const [Size(1280, 800), Size(360, 640)]) {
    testWidgets(
        'AdminPanelScreen fits all 4 cards on ${size.width.toInt()}x${size.height.toInt()} without scrolling',
        (tester) async {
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
            home: AdminPanelScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);
      expect(find.text('Officer Approvals (Pending)'), findsOneWidget);
      expect(find.text('Audit Logs & Security Stream'), findsOneWidget);
      expect(
        tester.getBottomRight(find.text('Audit Logs & Security Stream')).dy,
        lessThanOrEqualTo(size.height),
      );
    });
  }
}
