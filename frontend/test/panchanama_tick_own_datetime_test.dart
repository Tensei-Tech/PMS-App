// test/panchanama_tick_own_datetime_test.dart
// Attempt to Murder Inquest / Exhumation Panchanama (migration 0255): a
// panchanama tick whose date & time is a field of its own (one datetime
// field opened by the tick) shows that date & time inside the tick, like
// Spot Panchanama, and fills that field (not '<key>_date').
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:khakhi_diary/widgets/dynamic_form/dynamic_field_model.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_section_builder.dart';

DynamicFieldDef _f(int id, String key, String label, String type,
        {String? dep}) =>
    DynamicFieldDef(
      fieldDefId: id,
      fieldKey: key,
      fieldLabel: label,
      fieldSource: 'custom',
      fieldType: type,
      isRequired: false,
      displayOrder: id,
      section: 'Inquest & Exhumation Panchanama',
      dependsOnFieldKey: dep,
    );

void main() {
  testWidgets('ticking Inquest Panchanama: its date & time inside the tick',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fields = [
      _f(2100, 'atm_inquest_panchanama', 'Inquest Panchanama', 'checkbox'),
      _f(2110, 'atm_inquest_datetime', 'Date & Time of Inquest Panchanama',
          'datetime',
          dep: 'atm_inquest_panchanama'),
    ];
    final values = <String, dynamic>{};
    final changed = <String, dynamic>{};
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setState) => DynamicSectionCard(
              title: 'Inquest & Exhumation Panchanama',
              icon: Icons.assignment,
              fields: fields,
              controllers: {
                for (final f in fields) f.fieldKey: TextEditingController(),
              },
              values: values,
              onValueChanged: (k, v) {
                values[k] = v;
                changed[k] = v;
                // The tick may fill "now" while it is drawn
                WidgetsBinding.instance
                    .addPostFrameCallback((_) => setState(() {}));
              },
              columns: 4,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Date & Time of Inquest Panchanama', findRichText: true),
        findsNothing);

    await tester.tap(find.text('Inquest Panchanama'));
    await tester.pumpAndSettle();

    // Inside the tick, not a separate box below it
    expect(find.textContaining('Date & Time: ', findRichText: true),
        findsOneWidget);
    expect(find.text('Date & Time of Inquest Panchanama', findRichText: true),
        findsNothing);
    // The field itself is filled (today, now), not '<key>_date'
    expect(changed['atm_inquest_datetime']?.toString(),
        matches(RegExp(r'^\d\d/\d\d/\d{4} \d\d:\d\d$')));
    expect(changed.containsKey('atm_inquest_panchanama_date'), isFalse);
  });
}
