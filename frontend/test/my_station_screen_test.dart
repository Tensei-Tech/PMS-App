// My Station: a station officer or staff member sees only their own
// station: its head, its officers (PI to PSI) and its staff (ASI to PC).
// The admin panel sends them here instead of the district panel.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/screens/admin_panel_screen.dart';
import 'package:khakhi_diary/screens/my_station_screen.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/utils/police_hierarchy_helper.dart';
import 'package:provider/provider.dart';

class _Staff extends AuthProvider {
  _Staff(this._designation);
  final String _designation;
  @override
  String get designation => _designation;
  @override
  String get roleId => 'officer';
  @override
  String get stationName => 'Kamptee Police Station';
  @override
  String get stateCode => 'MH';
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const people = [
    {
      'uid': '1',
      'name': 'R. Deshmukh',
      'designation': 'PI',
      'is_station_head': true
    },
    {
      'uid': '2',
      'name': 'A. Khan',
      'designation': 'PSI',
      'is_station_head': false
    },
    {
      'uid': '3',
      'name': 'S. Patil',
      'designation': 'API',
      'is_station_head': false
    },
    {
      'uid': '7',
      'name': 'M. Wankhede',
      'designation': 'PSI',
      'is_station_head': true
    },
    {
      'uid': '4',
      'name': 'R. Shende',
      'designation': 'PC',
      'is_station_head': false
    },
    {
      'uid': '5',
      'name': 'P. Meshram',
      'designation': 'HC',
      'is_station_head': false
    },
    {
      'uid': '6',
      'name': 'V. Raut',
      'designation': 'ASI',
      'is_station_head': false
    },
  ];

  Future<void> pump(WidgetTester tester, Widget home,
      {String designation = 'HC', Size size = const Size(1366, 768)}) async {
    ApiService().setAuthToken('test-token');
    ApiService.clientForTesting = MockClient((request) async {
      if (request.url.path.contains('/my-station/staff/')) {
        return http.Response(
            jsonEncode(
                {'station_name': 'Kamptee Police Station', 'people': people}),
            200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('[]', 200,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => ApiService.clientForTesting = null);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _Staff(designation),
      child: MaterialApp(home: home),
    ));
    await tester.pumpAndSettle();
  }

  List<String> shownNames(WidgetTester tester) => [
        for (final t in tester.widgetList<Text>(find.byType(Text)))
          if (people.any((p) => p['name'] == t.data)) t.data!
      ];

  testWidgets('shows own station, one head, counts, officers and staff',
      (tester) async {
    await pump(tester, const MyStationScreen());
    expect(find.text('My station'), findsOneWidget);
    expect(find.text('Kamptee Police Station'), findsOneWidget);
    // Two accounts hold the head role: the higher rank (PI) is shown
    expect(find.byKey(const ValueKey('my-station-head')), findsOneWidget);
    expect(find.text('Station head: R. Deshmukh', findRichText: true),
        findsOneWidget);
    expect(find.text('Station head'), findsOneWidget); // the head's row
    String count(String label) => tester
        .widget<Text>(find
            .descendant(
                of: find.byKey(ValueKey('my-station-count-$label')),
                matching: find.byType(Text))
            .first)
        .data!;
    expect(count('Total'), '7');
    expect(count('Officers'), '4');
    expect(count('Staff'), '3');
    expect(shownNames(tester), [
      'R. Deshmukh', 'S. Patil', 'A. Khan', 'M. Wankhede', //
      'V. Raut', 'P. Meshram', 'R. Shende',
    ]);
  });

  testWidgets('search and rank chips narrow the cards', (tester) async {
    await pump(tester, const MyStationScreen());
    await tester.tap(find.byKey(const ValueKey('my-station-rank-PSI')));
    await tester.pumpAndSettle();
    expect(shownNames(tester), ['A. Khan', 'M. Wankhede']);
    await tester.tap(find.byKey(const ValueKey('my-station-rank-All')));
    await tester.enterText(find.byType(TextField), 'ra');
    await tester.pumpAndSettle();
    expect(shownNames(tester), ['V. Raut', 'P. Meshram']);
    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.pumpAndSettle();
    expect(find.text('No one matches that search.'), findsOneWidget);
  });

  testWidgets('a phone-width screen stacks the lists without overflow',
      (tester) async {
    await pump(tester, const MyStationScreen(), size: const Size(380, 800));
    expect(tester.takeException(), isNull);
    expect(find.text('Staff'), findsWidgets);
    expect(find.text('V. Raut'), findsOneWidget);
  });

  testWidgets('the admin panel opens My Station for station staff',
      (tester) async {
    for (final rank in ['PC', 'HC', 'ASI', 'PSI', 'API']) {
      await pump(tester, const AdminPanelScreen(), designation: rank);
      expect(find.byType(MyStationScreen), findsOneWidget, reason: rank);
      expect(find.text('District Admin Panel'), findsNothing, reason: rank);
    }
  });

  test('station staff never get the alert and reminder menu item', () {
    expect(PoliceHierarchyHelper.isStationStaff('officer'), isTrue);
    expect(PoliceHierarchyHelper.isStationStaff('station_head'), isFalse);
    expect(PoliceHierarchyHelper.isStationStaff('district_admin'), isFalse);
    expect(PoliceHierarchyHelper.isStationStaff(''), isFalse);
  });

  test('station staff see My Station in the menu, heads see Admin Panel', () {
    const station = 'Kamptee Police Station';
    for (final rank in ['HC', 'PC', 'ASI', 'PSI', 'API', 'PI']) {
      expect(
          PoliceHierarchyHelper.seesMyStation(rank, 'officer', station), isTrue,
          reason: rank);
    }
    expect(PoliceHierarchyHelper.seesMyStation('PI', 'station_head', station),
        isFalse);
    expect(PoliceHierarchyHelper.seesMyStation('HC', 'officer', ''), isFalse);
  });
}
