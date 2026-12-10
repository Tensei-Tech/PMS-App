import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/modules/core/models/base_record.dart';
import 'package:khakhi_diary/services/app_preloader.dart';
import 'package:khakhi_diary/utils/app_data_cache.dart';

ModuleRecord _case(String id) =>
    ModuleRecord.fromMap({'id': id, 'module_key': 'form_i_v'}, id);

void main() {
  const kamptee = PreloadTarget(
    uid: 'u1',
    stateCode: 'MH',
    station: 'Kamptee',
  );

  late List<String> recentCalls;
  late int settingsCalls;
  late int formsCalls;
  late List<String> order;
  late int cacheClears;
  late DateTime clock;

  setUp(() {
    AppPreloader.resetForTest();
    AppDataCache.resetForTest();
    recentCalls = [];
    settingsCalls = 0;
    formsCalls = 0;
    order = [];
    cacheClears = 0;
    clock = DateTime(2026, 12, 9, 10);
    AppPreloader.now = () => clock;
    AppDataCache.now = () => clock;
    AppDataCache.clearCaches = () => cacheClears++;
    AppPreloader.fetchSettings = () async => settingsCalls++;
    AppPreloader.fetchForms = () async {
      formsCalls++;
      order.add('forms');
    };
    AppPreloader.fetchCaseLists = (station) async {
      order.add('case lists:$station');
    };
    AppPreloader.fetchRecent = (station) async {
      recentCalls.add(station);
      order.add('cases');
      return [_case('01'), _case('02')];
    };
  });

  tearDown(() {
    AppPreloader.resetForTest();
    AppDataCache.resetForTest();
  });

  test('loads settings and Recent Cases for the station', () async {
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    expect(recentCalls, ['Kamptee']);
    expect(settingsCalls, 1);
    final ready = AppPreloader.takeReadyRecentCases('Kamptee');
    expect(ready?.map((r) => r.id), ['01', '02']);
  });

  test('loads the forms too, after the cases', () async {
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    expect(formsCalls, 1);
    expect(order, ['cases', 'case lists:Kamptee', 'forms']);
    // Same officer again: forms are not loaded twice.
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    expect(formsCalls, 1);
  });

  test('case lists use ALL for an officer without a station', () async {
    AppPreloader.start(
        const PreloadTarget(uid: 'u9', stateCode: 'MH', station: ''));
    await pumpEventQueue();
    expect(order, contains('case lists:ALL'));
  });

  test('a failing case-list load still loads the forms', () async {
    AppPreloader.fetchCaseLists = (_) async => throw Exception('offline');
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    expect(formsCalls, 1);
  });

  test('preloaded cases are handed over once only', () async {
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    expect(AppPreloader.takeReadyRecentCases('Kamptee'), isNotNull);
    expect(AppPreloader.takeReadyRecentCases('Kamptee'), isNull);
    expect(AppPreloader.takeRecentCases('Kamptee'), isNull);
  });

  test('a second start for the same officer does not load again', () async {
    AppPreloader.start(kamptee);
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    expect(recentCalls, hasLength(1));
    expect(settingsCalls, 1);
  });

  test('while still loading, the dashboard gets the running load', () async {
    final pending = Completer<List<ModuleRecord>?>();
    AppPreloader.fetchRecent = (station) {
      recentCalls.add(station);
      return pending.future;
    };
    AppPreloader.start(kamptee);
    expect(AppPreloader.takeReadyRecentCases('Kamptee'), isNull);
    final running = AppPreloader.takeRecentCases('Kamptee');
    expect(running, isNotNull);
    pending.complete([_case('07')]);
    expect((await running)!.single.id, '07');
    expect(recentCalls, hasLength(1));
  });

  test('cases of another station are not used', () async {
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    expect(AppPreloader.takeReadyRecentCases('Nagpur'), isNull);
    expect(AppPreloader.takeRecentCases('Nagpur'), isNull);
  });

  test('no station: loads ALL, as the dashboard asks', () async {
    AppPreloader.start(
      const PreloadTarget(uid: 'u1', stateCode: 'MH', station: ''),
    );
    await pumpEventQueue();
    expect(recentCalls, ['ALL']);
    expect(AppPreloader.takeReadyRecentCases('ALL'), isNotNull);
  });

  test('cases older than two minutes are not used', () async {
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    clock = clock.add(const Duration(minutes: 3));
    expect(AppPreloader.takeReadyRecentCases('Kamptee'), isNull);
  });

  test('keeps the dashboard from clearing what was preloaded', () async {
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    final clearsAfterPreload = cacheClears;
    // The dashboard checks the cache for the same officer when it opens.
    final cleared = AppDataCache.ensureFresh(kamptee.scope);
    expect(cleared, isFalse);
    expect(cacheClears, clearsAfterPreload);
  });

  test('after login or logout clears the caches, it loads again', () async {
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    AppDataCache.clearAll();
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    expect(recentCalls, hasLength(2));
    expect(settingsCalls, 2);
  });

  test('a failed load never throws; the dashboard loads it itself', () async {
    AppPreloader.fetchRecent = (_) async => throw Exception('offline');
    AppPreloader.fetchSettings = () async => throw Exception('offline');
    AppPreloader.fetchForms = () async => throw Exception('offline');
    AppPreloader.start(kamptee);
    await pumpEventQueue();
    expect(AppPreloader.takeReadyRecentCases('Kamptee'), isNull);
  });
}
