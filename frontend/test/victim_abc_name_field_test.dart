import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_control_factory.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_field_model.dart';
import 'package:khakhi_diary/widgets/dynamic_form/victim_abc_name_field.dart';

void main() {
  test('abcVictimName keeps only the number', () {
    expect(abcVictimName('89'), 'ABC 89');
    expect(abcVictimName('089'), 'ABC 89');
    expect(abcVictimName('abc12'), 'ABC 12');
    expect(abcVictimName(''), isNull);
    expect(abcVictimName('0'), isNull);
    expect(abcVictimName('x9'), isNull);
  });

  Future<(TextEditingController, List<dynamic>)> pump(WidgetTester tester,
      {String? value, bool required = false}) async {
    final controller = TextEditingController(text: value ?? '');
    final changes = <dynamic>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Form(
            child: SizedBox(
              width: 300,
              child: StatefulBuilder(
                builder: (context, setState) => DynamicControlFactory(
                  fieldDef: DynamicFieldDef(
                    fieldDefId: 1,
                    fieldLabel: 'Name',
                    fieldKey: 'caw_victim_name',
                    fieldSource: 'custom',
                    fieldType: 'dropdown',
                    isRequired: required,
                    displayOrder: 10,
                    options: const [],
                    optionsSource: '/api/options/caw_victim_names/',
                  ),
                  controller: controller,
                  value: controller.text.isEmpty ? null : controller.text,
                  onChanged: (v) => setState(() => changes.add(v)),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return (controller, changes);
  }

  Finder number() => find.byKey(const ValueKey('victim_abc_number'));
  Finder addBtn() => find.byKey(const ValueKey('victim_abc_add'));

  testWidgets('victim names dropdown becomes the ABC number field',
      (tester) async {
    await pump(tester);
    expect(find.byType(VictimAbcNameField), findsOneWidget);
    // No fixed ABC 1 - 20 list
    expect(find.text('ABC 1'), findsNothing);
  });

  testWidgets('typing a number adds and selects ABC <number>', (tester) async {
    final (controller, changes) = await pump(tester);
    await tester.tap(find.byKey(const ValueKey('victim_abc_box')));
    await tester.pumpAndSettle();

    await tester.enterText(number(), '0a8x9');
    await tester.tap(addBtn());
    await tester.pumpAndSettle();

    expect(controller.text, 'ABC 89');
    expect(changes.last, 'ABC 89');
    // Panel closes; the box shows the chosen name
    expect(find.byKey(const ValueKey('victim_abc_panel')), findsNothing);
    expect(find.text('ABC 89'), findsOneWidget);
  });

  testWidgets('empty or repeated number shows an error', (tester) async {
    await pump(tester, value: 'ABC 12');
    await tester.tap(find.byKey(const ValueKey('victim_abc_box')));
    await tester.pumpAndSettle();

    // The saved name is listed
    expect(find.text('ABC 12'), findsNWidgets(2));

    await tester.tap(addBtn());
    await tester.pumpAndSettle();
    expect(find.text('Enter a number'), findsOneWidget);

    await tester.enterText(number(), '12');
    await tester.tap(addBtn());
    await tester.pumpAndSettle();
    expect(find.text('Already added'), findsOneWidget);
  });

  testWidgets('required and empty fails validation', (tester) async {
    await pump(tester, required: true);
    final form = tester.state<FormState>(find.byType(Form));
    expect(form.validate(), isFalse);
    await tester.pump();
    expect(find.text('Name is required'), findsOneWidget);
  });
}
