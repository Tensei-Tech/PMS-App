import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_person_fields.dart';

void main() {
  testWidgets('Religion list: one Other, and it opens the text box',
      (tester) async {
    final ctrl = TextEditingController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PickOrTypeField(
          controller: ctrl,
          label: 'Religion',
          choices: kReligionChoices,
          decoration: const InputDecoration(),
        ),
      ),
    ));
    await tester.tap(find.byType(PickOrTypeField));
    await tester.pumpAndSettle();
    for (final r in ['Hindu', 'Muslim', 'Christian', 'Sikh', 'Buddhist']) {
      expect(find.text(r), findsWidgets);
    }
    expect(find.text('Other (type)'), findsNothing);
    expect(find.text('Other'), findsWidgets);

    await tester.tap(find.text('Other').last);
    await tester.pumpAndSettle();
    final box = find.descendant(
        of: find.byType(PickOrTypeField), matching: find.byType(TextField));
    expect(box, findsOneWidget);
    await tester.enterText(box, 'Parsi');
    expect(ctrl.text, 'Parsi');
  });
}
