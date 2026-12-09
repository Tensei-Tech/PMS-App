import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:khakhi_diary/l10n/app_localizations.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/screens/feedback_form_screen.dart';

void main() {
  for (final size in const [Size(1280, 800), Size(360, 640)]) {
    testWidgets(
        'FeedbackFormScreen fits in one screen on ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: FeedbackFormScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('What is this about?'), findsOneWidget);
      expect(find.text('Min 10 characters'), findsOneWidget);
      expect(find.text('Send Feedback'), findsOneWidget);
      expect(
        tester.getBottomRight(find.text('Send Feedback')).dy,
        lessThanOrEqualTo(size.height),
      );
    });
  }

  testWidgets(
      'FeedbackFormScreen updates guidance for topic and message length',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: FeedbackFormScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bug / Issue'));
    await tester.pump();
    expect(
      find.text('Which screen had an issue, and what happened?'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextFormField).last, 'Short');
    await tester.pump();
    expect(find.text('5/10 min characters'), findsOneWidget);

    await tester.enterText(
      find.byType(TextFormField).last,
      'Search bar loses focus after clear',
    );
    await tester.pump();
    expect(find.text('Ready to send'), findsOneWidget);
  });
}
