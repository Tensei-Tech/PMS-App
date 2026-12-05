import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/utils/category_navigation_helper.dart';

void main() {
  testWidgets(
      'handleDashboardCategoryTap opens immediately with skeleton and ignores rapid double taps',
      (tester) async {
    int tapCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  tapCount++;
                  CategoryNavigationHelper.handleDashboardCategoryTap(
                    context: context,
                    categoryName: 'Sample Category',
                    moduleKey: 'sample_cat',
                  );
                  // Second immediate call within 400ms must be ignored by lock.
                  CategoryNavigationHelper.handleDashboardCategoryTap(
                    context: context,
                    categoryName: 'Sample Category',
                    moduleKey: 'sample_cat',
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tapCount, 1);
    expect(find.text('Sample Category'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 350));

    // Only ONE route was pushed, so a single pop returns to the home button.
    final navState = tester.state<NavigatorState>(find.byType(Navigator));
    expect(navState.canPop(), isTrue);
    navState.pop();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Open'), findsOneWidget);
    expect(navState.canPop(), isFalse);
  });
}
