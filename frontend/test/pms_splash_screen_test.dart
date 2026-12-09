import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:khakhi_diary/screens/pms_splash_screen.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<int> playSplash(WidgetTester tester, SplashStyle style) async {
    var finished = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PmsSplashScreen(style: style, onFinished: () => finished++),
      ),
    );
    expect(find.byKey(const Key('pms-splash')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(finished, 0, reason: 'still playing halfway through');
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pump();
    return finished;
  }

  for (final style in SplashStyle.values) {
    testWidgets('$style plays and then reports it is done once', (
      tester,
    ) async {
      expect(await playSplash(tester, style), 1);
      // Nothing more is reported afterwards.
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shield style ends showing the full name, no PMS letters', (
    tester,
  ) async {
    await playSplash(tester, SplashStyle.shieldDraw);
    expect(find.text('Police'), findsOneWidget);
    expect(find.text('Management'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);
    expect(find.text('P'), findsNothing);
    expect(find.text('PMS'), findsNothing);
    expect(find.text('Safe • Swift • Secure'), findsOneWidget);
    expect(find.text('Maharashtra Police'), findsOneWidget);
    // One word per line, top to bottom, all in white.
    final police = tester.getTopLeft(find.text('Police')).dy;
    final management = tester.getTopLeft(find.text('Management')).dy;
    final system = tester.getTopLeft(find.text('System')).dy;
    expect(police < management && management < system, isTrue);
    for (final w in ['Police', 'Management', 'System']) {
      expect(tester.widget<Text>(find.text(w)).style?.color, Colors.white);
    }
  });

  testWidgets('J4 shield is drawn with its star, no book or logo icons', (
    tester,
  ) async {
    await playSplash(tester, SplashStyle.shieldDraw);
    expect(find.byKey(const Key('pms-splash-shield')), findsOneWidget);
    expect(find.byKey(const Key('pms-splash-bar')), findsOneWidget);
    expect(find.byIcon(Icons.menu_book_rounded), findsNothing);
    expect(find.byType(Icon), findsNothing);
  });

  test('J4 shield has a pointed top and the star sits inside it', () {
    const box = Size(100, 110);
    final shield = j4ShieldPath(box);
    final star = j4StarPath(box);
    // Pointed top: the centre top point is higher than the corners.
    expect(shield.contains(const Offset(50, 8)), isTrue);
    expect(shield.contains(const Offset(12, 8)), isFalse);
    // Every star point is inside the shield.
    final b = star.getBounds();
    for (final p in [b.topCenter, b.centerLeft, b.centerRight, b.bottomLeft]) {
      expect(shield.contains(p), isTrue, reason: '$p inside the shield');
    }
  });

  testWidgets('shield style fits a small phone without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await playSplash(tester, SplashStyle.shieldDraw);
    expect(tester.takeException(), isNull);
  });

  testWidgets('beacon style ends showing PMS and the motto', (tester) async {
    await playSplash(tester, SplashStyle.beaconDrop);
    expect(find.text('PMS'), findsOneWidget);
    expect(find.text('सद्रक्षणाय खलनिग्रहणाय'), findsOneWidget);
    expect(find.text('Maharashtra Police'), findsOneWidget);
  });

  testWidgets('words style ends showing the app name', (tester) async {
    await playSplash(tester, SplashStyle.wordsMerge);
    expect(find.text('Police Management System'), findsOneWidget);
  });

  testWidgets('reduce motion skips the animation', (tester) async {
    var finished = 0;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: PmsSplashScreen(onFinished: () => finished++),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(finished, 1);
  });

  test('splash style names from the ?splash= link', () {
    expect(splashStyleFrom('shield'), SplashStyle.shieldDraw);
    expect(splashStyleFrom('BEACON'), SplashStyle.beaconDrop);
    expect(splashStyleFrom('words'), SplashStyle.wordsMerge);
    expect(splashStyleFrom('k'), SplashStyle.beaconDrop);
    expect(splashStyleFrom(null), kAppSplashStyle);
    expect(splashStyleFrom('other'), kAppSplashStyle);
  });
}
