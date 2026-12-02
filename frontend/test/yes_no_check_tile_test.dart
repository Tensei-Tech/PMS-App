// test/yes_no_check_tile_test.dart
// A Yes / No radio ("Witness Examined") is drawn as one checkbox tile:
// ticking saves "Yes", unticking "No", untouched stays empty.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:khakhi_diary/widgets/dynamic_form/dynamic_control_factory.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_field_model.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_section_builder.dart';

DynamicFieldDef _radio(String key, String label,
        {List<String> options = const [], String? source}) =>
    DynamicFieldDef(
      fieldDefId: 1,
      fieldKey: key,
      fieldLabel: label,
      fieldSource: 'custom',
      fieldType: 'radio',
      isRequired: false,
      displayOrder: 1,
      options: options,
      optionsSource: source,
    );

void main() {
  Future<List<dynamic>> pump(WidgetTester tester, DynamicFieldDef def,
      {dynamic value}) async {
    final saved = <dynamic>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DynamicControlFactory(
          fieldDef: def,
          value: value,
          onChanged: saved.add,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return saved;
  }

  testWidgets('yes_no source: one tile, numbering dropped, tick saves Yes/No',
      (tester) async {
    final saved = await pump(
        tester,
        _radio('theft_anpr_checked', '6. ANPR Data Checked',
            source: '/api/options/yes_no/'));
    expect(find.text('ANPR Data Checked'), findsOneWidget);
    expect(find.text('Yes'), findsNothing);
    expect(find.text('No'), findsNothing);
    expect(saved, isEmpty); // not answered yet

    await tester.tap(find.byKey(const ValueKey('yes_no_theft_anpr_checked')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('yes_no_theft_anpr_checked')));
    await tester.pumpAndSettle();
    expect(saved, ['Yes', 'No']);
  });

  testWidgets('inline Yes / No options; a saved Yes shows ticked',
      (tester) async {
    await pump(tester,
        _radio('witness', 'Witness Examined', options: const ['Yes', 'No']),
        value: 'Yes');
    final icon = find.descendant(
        of: find.byKey(const ValueKey('yes_no_witness')),
        matching: find.byIcon(Icons.check));
    expect(icon, findsOneWidget);
  });

  testWidgets('a section: six Yes / No tiles go three to a line',
      (tester) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final keys = ['a', 'b', 'c', 'd', 'e', 'f'];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DynamicSectionCard(
            title: 'Investigation Checks',
            icon: Icons.fact_check_outlined,
            fields: [
              for (var i = 0; i < keys.length; i++)
                _radio(keys[i], 'Check ${keys[i]}',
                        source: '/api/options/yes_no/')
                    .copyWith(section: 'Investigation Checks'),
            ],
            values: const {},
            controllers: const {},
            onValueChanged: (_, __) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    double top(String k) =>
        tester.getTopLeft(find.byKey(ValueKey('yes_no_$k'))).dy;
    expect(top('b'), top('a'));
    expect(top('c'), top('a'));
    expect(top('d'), greaterThan(top('a')));
    expect(top('e'), top('d'));
    expect(top('f'), top('d'));
  });

  testWidgets('other radios keep their options', (tester) async {
    await pump(tester,
        _radio('mode', 'Mode', options: const ['Day', 'Night', 'Unknown']));
    expect(find.text('Day'), findsOneWidget);
    expect(find.byKey(const ValueKey('yes_no_mode')), findsNothing);
  });
}
