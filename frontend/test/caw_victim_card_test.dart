// test/caw_victim_card_test.dart
// Crime Against Women victim card: two aligned lines, Major / Minor age in
// one box, Religion pick-or-type, Mobile Number "Taken" tick.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:khakhi_diary/widgets/dynamic_form/dynamic_field_model.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_person_fields.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_section_builder.dart';

DynamicFieldDef _f(int i, String key, String label, String type,
        {Map<String, dynamic>? config, List<String> options = const []}) =>
    DynamicFieldDef(
      fieldDefId: i,
      fieldKey: key,
      fieldLabel: label,
      fieldSource: 'custom',
      fieldType: type,
      isRequired: false,
      displayOrder: i,
      section: 'CAW - Victims',
      options: options,
      fieldConfig: config,
    );

final _fields = [
  _f(1, 'name', 'Name', 'dropdown', options: ['TEST A']),
  _f(2, 'age', 'Age', 'number',
      config: {'adult_from': 18, 'minor_form': 'POCSO'}),
  _f(3, 'gender', 'Gender', 'dropdown', options: ['Female']),
  _f(4, 'religion', 'Religion', 'text', config: {
    'choices': ['Hindu', 'Muslim']
  }),
  _f(5, 'caste', 'Caste', 'text'),
  _f(6, 'occupation', 'Occupation', 'text'),
  _f(7, 'mobile', 'Mobile Number', 'checkbox', config: {'check_text': 'Taken'}),
  _f(8, 'address', 'Address', 'textarea'),
];

Future<Map<String, dynamic>> _pump(WidgetTester tester,
    {Map<String, dynamic>? saved,
    double width = 1300,
    int columns = 5,
    List<DynamicFieldDef>? fields}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final defs = fields ?? _fields;
  final values = <String, dynamic>{...?saved};
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: DynamicSectionCard(
          title: 'CAW - Victims',
          icon: Icons.person,
          fields: defs,
          controllers: {
            for (final f in defs)
              f.fieldKey: TextEditingController(
                  text: values[f.fieldKey]?.toString() ?? ''),
          },
          values: values,
          onValueChanged: (k, v) => values[k] = v,
          columns: columns,
          dense: true,
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return values;
}

List<Rect> _boxes(WidgetTester tester) => [
      for (final e in find.byType(InputDecorator).evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ];

void _expectAligned(List<Rect> b) {
  expect(b.length, 8);
  for (final r in b) {
    expect(r.height, closeTo(b.first.height, 0.6), reason: '$b');
  }
  for (final r in b.sublist(0, 5)) {
    expect(r.top, closeTo(b[0].top, 1));
    expect(r.width, closeTo(b[0].width, 1));
  }
  for (final r in b.sublist(5)) {
    expect(r.top, closeTo(b[5].top, 1));
  }
  expect(b[5].top, greaterThan(b[0].bottom));
  expect(b[6].left, closeTo(b[1].left, 1)); // Mobile under Age
  expect(b[7].right, closeTo(b[4].right, 1)); // Address up to Caste
}

void main() {
  for (final width in [1000.0, 1300.0, 1600.0]) {
    testWidgets('five on the first line, three below, aligned ($width)',
        (tester) async {
      await _pump(tester, width: width);
      _expectAligned(_boxes(tester));
      await tester.tap(find.text('Major'));
      await tester.pumpAndSettle();
      _expectAligned(_boxes(tester));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Major hides Minor and takes the age in the same box',
      (tester) async {
    final values = await _pump(tester);
    await tester.tap(find.text('Major'));
    await tester.pumpAndSettle();
    expect(find.text('Minor'), findsNothing);
    final age = find.descendant(
        of: find.byType(MajorMinorAgeField), matching: find.byType(TextField));
    await tester.enterText(age, '17');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.text('Major is 18 or above'), findsOneWidget);
    await tester.enterText(age, '18');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.text('Major is 18 or above'), findsNothing);
    expect(values['age'], '18');

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Minor'), findsOneWidget);
    expect(values['age'], '');
  });

  testWidgets('a saved age opens as the age', (tester) async {
    await _pump(tester, saved: {'age': '27', 'religion': 'Parsi'});
    expect(find.text('27'), findsOneWidget);
    expect(find.text('Minor'), findsNothing);
    expect(find.text('Parsi'), findsOneWidget); // typed religion
  });

  testWidgets('Minor calls onMinor', (tester) async {
    var minor = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MajorMinorAgeField(
          controller: TextEditingController(),
          label: 'Age',
          adultFrom: 18,
          decoration: const InputDecoration(),
          onMinor: () => minor++,
        ),
      ),
    ));
    await tester.tap(find.text('Minor'));
    expect(minor, 1);
  });

  testWidgets('Religion: pick, or Other (type) in the same box',
      (tester) async {
    final values = await _pump(tester);
    await tester.tap(find.byType(PickOrTypeField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hindu').last);
    await tester.pumpAndSettle();
    expect(values['religion'], 'Hindu');

    await tester.tap(find.text('Hindu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other (type)').last);
    await tester.pumpAndSettle();
    final box = find.descendant(
        of: find.byType(PickOrTypeField), matching: find.byType(TextField));
    await tester.enterText(box, 'Parsi');
    expect(values['religion'], 'Parsi');
    await tester.enterText(box, '');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.text('Select Religion'), findsOneWidget);
  });

  testWidgets('Mobile Number: a Taken tick', (tester) async {
    final values = await _pump(tester);
    expect(find.text('Mobile Number'), findsOneWidget);
    await tester.tap(find.text('Taken'));
    await tester.pumpAndSettle();
    expect(values['mobile'], true);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(values['mobile'], false);
  });

  for (final width in [1000.0, 1300.0, 1600.0]) {
    testWidgets('Medical & Statements: four ticks per line ($width)',
        (tester) async {
      // Short names: the test font is much wider than the real one
      const labels = ['One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven'];
      final values = await _pump(tester, width: width, columns: 4, saved: {
        's5': 'Yes'
      }, fields: [
        for (var i = 0; i < labels.length; i++)
          DynamicFieldDef(
            fieldDefId: i,
            fieldKey: 's$i',
            fieldLabel: labels[i],
            fieldSource: 'custom',
            fieldType: 'radio',
            isRequired: false,
            displayOrder: i,
            section: 'CAW - Medical & Statements',
            optionsSource: '/api/options/yes_no/',
            // The server sends the options in the config too
            options: const ['Yes', 'No'],
            fieldConfig: const {'check_text': 'Taken'},
          ),
      ]);
      final b = _boxes(tester);
      expect(b.length, 7);
      for (var i = 0; i < 7; i++) {
        expect(b[i].height, closeTo(b[0].height, 0.6));
        expect(b[i].width, closeTo(b[0].width, 1));
        expect(b[i].left, closeTo(b[i % 4].left, 1));
        expect(b[i].top, closeTo(b[i < 4 ? 0 : 4].top, 1));
      }
      expect(tester.widget<Checkbox>(find.byType(Checkbox).at(5)).value, true);
      await tester.tap(find.text('Taken').first);
      await tester.pumpAndSettle();
      expect(values['s0'], 'Yes');
      await tester.tap(find.text('Taken').first);
      await tester.pumpAndSettle();
      expect(values['s0'], 'No');
    });
  }

  group('Post-Mortem ticks with their date', () {
    DynamicFieldDef def(int i, String key, String label, String type,
            {Map<String, dynamic>? config, String? on}) =>
        DynamicFieldDef(
          fieldDefId: i,
          fieldKey: key,
          fieldLabel: label,
          fieldSource: 'custom',
          fieldType: type,
          isRequired: false,
          displayOrder: i,
          section: 'CAW - DNA, Post-Mortem & FSL',
          options: type == 'radio' ? const ['Yes', 'No'] : const [],
          dependsOnFieldKey: on,
          dependsOnValue: on == null ? null : 'Yes',
          fieldConfig: config,
        );
    final fields = [
      // An ordinary Yes / No tile just before them (Accused FSL Report)
      def(0, 'fsl', 'FSL tile', 'radio'),
      for (final (i, k, on) in [
        (1, 'caw_postmortem', null),
        (3, 'rep', 'caw_postmortem'),
        (5, 'vis', 'caw_postmortem'),
        (7, 'visrep', 'caw_postmortem'),
      ]) ...[
        def(i, k, 'Tick $k', 'radio', config: {'with_date': true}, on: on),
        def(i + 1, '${k}_date', 'Tick $k Date', 'date', on: k),
      ],
    ];

    testWidgets('four on one line, one date each', (tester) async {
      await _pump(tester,
          columns: 2, fields: fields, saved: {'caw_postmortem': 'Yes'});
      Rect at(String k) => tester.getRect(find.text('Tick $k'));
      for (final k in ['rep', 'vis', 'visrep']) {
        expect(at(k).top, closeTo(at('caw_postmortem').top, 1));
      }
      expect(at('caw_postmortem').top,
          greaterThan(tester.getRect(find.text('FSL tile')).bottom));
      expect(_boxes(tester).length, 4);
      expect(find.textContaining('Date'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('says to click; the date opens and clears', (tester) async {
      final values = await _pump(tester, columns: 2, fields: fields);
      final icon = find.byIcon(Icons.calendar_today_rounded);
      final add = find.text('Click to add date');
      final message = find.textContaining('Tick Post-Mortem to open');
      expect(icon, findsNothing);
      expect(message, findsOneWidget);
      final before = _boxes(tester).single;

      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(values['caw_postmortem'], 'Yes');
      expect(message, findsNothing);
      expect(icon, findsOneWidget);
      expect(add, findsNWidgets(3));
      // Nothing moves when the date takes the message's place
      final after = _boxes(tester);
      expect(after.first.left, closeTo(before.left, 1));
      expect(after.first.width, closeTo(before.width, 1));
      for (final r in after) {
        expect(r.height, closeTo(before.height, 0.6));
      }

      await tester.tap(icon, warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(values['caw_postmortem_date'], matches(r'^\d\d/\d\d/\d{4}$'));

      await tester.tap(find.text('Tick caw_postmortem'));
      await tester.pumpAndSettle();
      expect(values['caw_postmortem'], 'No');
      expect(values['caw_postmortem_date'] ?? '', '');
      expect(add, findsOneWidget);
    });
  });

  group('DNA steps', () {
    DynamicFieldDef def(int i, String key, String type,
            {Map<String, dynamic>? config, String? on}) =>
        DynamicFieldDef(
          fieldDefId: i,
          fieldKey: key,
          fieldLabel: key,
          fieldSource: 'custom',
          fieldType: type,
          isRequired: false,
          displayOrder: i,
          section: 'CAW - DNA, Post-Mortem & FSL',
          options: [
            if (type == 'radio') ...['Yes', 'No'],
            if (i == 0) 'Not Applicable',
          ],
          dependsOnFieldKey: on,
          dependsOnValue: on == null ? null : 'Yes',
          fieldConfig: config,
        );
    final fields = [
      def(0, 'dna', 'radio',
          config: {'step': 1, 'step_label': 'Taken', 'step_title': 'Victim'}),
      def(1, 'sent', 'radio',
          config: {'step': 2, 'step_label': 'Sent', 'with_date': true},
          on: 'dna'),
      def(2, 'sent_date', 'date', on: 'sent'),
      def(3, 'report', 'radio',
          config: {'step': 3, 'step_label': 'Report', 'with_date': true},
          on: 'dna'),
      def(4, 'report_date', 'date', on: 'report'),
    ];

    for (final width in [340.0, 500.0, 900.0, 1300.0]) {
      testWidgets('steps are locked until Yes ($width)', (tester) async {
        final values =
            await _pump(tester, columns: 2, fields: fields, width: width);
        expect(find.text('Victim'), findsOneWidget);
        final add = find.text('Click to add date');
        expect(add, findsNWidgets(2));
        await tester.tap(add.first, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(values['sent'], isNot('Yes'));

        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Yes').last);
        await tester.pumpAndSettle();
        expect(values['dna'], 'Yes');
        await tester.tap(add.first);
        await tester.pumpAndSettle();
        expect(values['sent'], 'Yes');
        expect(add, findsOneWidget);
        await tester.tap(find.byIcon(Icons.calendar_today_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(values['sent_date'], matches(r'^\d\d/\d\d/\d{4}$'));

        // Clicking the step again undoes it, with its date
        await tester.tap(find.text('Sent'));
        await tester.pumpAndSettle();
        expect(values['sent'], 'No');
        expect(values['sent_date'] ?? '', '');

        // No: what was filled after it goes
        await tester.tap(find.text('Report'));
        await tester.pumpAndSettle();
        expect(values['report'], 'Yes');
        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('No').last);
        await tester.pumpAndSettle();
        expect(values['report'] ?? '', '');
        expect(add, findsNWidgets(2));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('three steps on one line, boxes level', (tester) async {
      await _pump(tester,
          columns: 2, fields: fields, saved: {'dna': 'Yes', 'sent': 'Yes'});
      final b = _boxes(tester);
      expect(b.length, 3);
      for (final r in b) {
        expect(r.top, closeTo(b[0].top, 1));
        expect(r.height, closeTo(b[0].height, 0.6));
        expect(r.width, closeTo(b[0].width, 1));
      }
    });
  });
}
