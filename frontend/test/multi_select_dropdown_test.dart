// A multi-select with field_config {"picker": "dropdown"} (Mischief: Type of
// Mischief): the choices open in a list under the box, more than one can be
// ticked, and "Other" opens a box to type.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_control_factory.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_field_model.dart';

const _choices = [
  'Ownership: Government',
  'Ownership: Private',
  'Estimated Loss Amount (₹)',
  'Actual Loss Amount (₹)',
  'Method of Damage',
  'Other',
];

DynamicFieldDef _field({Map<String, dynamic>? config}) => DynamicFieldDef(
      fieldDefId: 1,
      fieldKey: 'mischief_type',
      fieldLabel: '1. Type of Mischief',
      fieldSource: 'custom',
      fieldType: 'multi_select',
      isRequired: false,
      section: 'Damage Property Details',
      displayOrder: 1,
      options: _choices,
      fieldConfig: config,
    );

Future<List<dynamic>> _pump(WidgetTester tester, DynamicFieldDef field,
    {dynamic value}) async {
  final changes = <dynamic>[];
  dynamic current = value;
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: SizedBox(
          width: 300,
          child: StatefulBuilder(
            builder: (context, setState) => DynamicControlFactory(
              fieldDef: field,
              value: current,
              onChanged: (v) => setState(() {
                current = v;
                changes.add(v);
              }),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
  return changes;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('list is hidden until the box is tapped; several can be ticked',
      (tester) async {
    final changes = await _pump(tester, _field(config: {'picker': 'dropdown'}));
    expect(find.text('Ownership: Private'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.tap(find.byIcon(Icons.arrow_drop_down_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing); // a list, not a dialog
    expect(find.text('Other (type)'), findsOneWidget);

    await tester.tap(find.text('Ownership: Private'));
    await tester.pump();
    // Fifth choice: below the four rows shown, so scroll to it
    await tester.ensureVisible(find.text('Method of Damage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Method of Damage'));
    await tester.pump();
    expect(changes.last, ['Ownership: Private', 'Method of Damage']);
    expect(find.text('2 selected'), findsOneWidget);
  });

  testWidgets('"Other" opens a box; the typed text is saved', (tester) async {
    final changes = await _pump(tester, _field(config: {'picker': 'dropdown'}));
    await tester.tap(find.byIcon(Icons.arrow_drop_down_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Other (type)'));
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Wall painted');
    await tester.pump();
    expect(changes.last, ['Wall painted']);
  });

  testWidgets('a saved row value ("a, typed") ticks the choice and Other',
      (tester) async {
    await _pump(tester, _field(config: {'picker': 'dropdown'}),
        value: 'Ownership: Private, Wall painted');
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_drop_down_rounded));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Wall painted');
  });

  testWidgets('without picker "dropdown" the dialog is unchanged',
      (tester) async {
    await _pump(tester, _field());
    await tester.tap(find.byIcon(Icons.arrow_drop_down_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });
}
