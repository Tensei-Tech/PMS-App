import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:khakhi_diary/screens/about_app_screen.dart';

void main() {
  for (final size in const [Size(1280, 800), Size(360, 640)]) {
    testWidgets(
        'AboutAppScreen fits in one screen on ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(
          home: AboutAppScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final footerFinder = find.textContaining('2026 PMS');
      expect(footerFinder, findsOneWidget);
      expect(
        tester.getBottomRight(footerFinder).dy,
        lessThanOrEqualTo(size.height),
      );
    });
  }
}
