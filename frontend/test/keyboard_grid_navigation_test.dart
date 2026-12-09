import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/providers/case_provider.dart';
import 'package:khakhi_diary/providers/module_registry.dart';
import 'package:khakhi_diary/providers/settings_provider.dart';
import 'package:khakhi_diary/providers/theme_provider.dart';
import 'package:khakhi_diary/screens/about_app_screen.dart';
import 'package:khakhi_diary/screens/category_subtabs_screen.dart';
import 'package:khakhi_diary/screens/form_i_v_selection_screen.dart';
import 'package:khakhi_diary/screens/form_vi_selection_screen.dart';
import 'package:khakhi_diary/screens/standalone_selection_screen.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/services/case_service.dart';
import 'package:khakhi_diary/widgets/keyboard_grid_navigator.dart';
import 'package:khakhi_diary/widgets/modern_date_filter_calendar.dart';
import 'package:khakhi_diary/widgets/my_cases_module_selector.dart';
import 'package:khakhi_diary/widgets/sub_tab_host.dart';
import 'utils/mock_api_client.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    ApiService.clientForTesting = createMockApiClient();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
  });

  tearDownAll(() {
    ApiService.clientForTesting = null;
    CaseService().clearCategoryCache();
  });

  Widget wrapApp(Widget home) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
          ChangeNotifierProvider(create: (_) => CaseProvider()),
          ...moduleProviders,
        ],
        child: MaterialApp(home: home),
      );

  Future<void> pumpDesktop(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrapApp(home));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  String? focusedCardCategory() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return null;
    final card = ctx.findAncestorWidgetOfExactType<CategoryGridCard>();
    return card?.rawCategory ?? card?.category;
  }

  testWidgets(
      'Form I-V supports 2D arrow traversal, offscreen End/Home, search exit/entry, and Enter',
      (tester) async {
    final categories = [
      'Murder',
      'Attempt to Murder',
      'Dacoity',
      'Robbery',
      'HBT',
      'Riot',
      'Unlawful Assembly',
      'CBT',
      'Cheating',
      'Mischief',
      'Assault on Public Servant',
      'Rape',
      'Molestation',
      'Extortion',
      'Theft',
      'Hurt',
      'Sand Theft',
      'Kidnapping/Missing',
      'Two/Four Wheeler Theft',
      'Other IPC',
    ];
    CaseService().setFormTabsCache('1_5', [
      for (final c in categories) {'tab_name': c},
    ]);

    await pumpDesktop(
      tester,
      const FormIVSelectionScreen(mode: FormIVSelectionMode.browse),
    );

    // ArrowRight enters grid at index 0 ("All"), then moves to "Murder" (1).
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focusedCardCategory(), FormIVSelectionScreen.allFilterLabel);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focusedCardCategory(), 'Murder');

    // ArrowDown moves by 4 columns (1366px width => 4 cols) to index 5 ("HBT").
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focusedCardCategory(), 'HBT');

    // ArrowUp moves back to row 0 ("Murder"), then ArrowUp moves focus to search.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(focusedCardCategory(), 'Murder');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    final searchField = find.byKey(const Key('form-iv-category-search'));
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<TextField>()
          ?.key,
      const Key('form-iv-category-search'),
    );

    // Typing and pressing ArrowLeft/ArrowRight stays inside the TextField.
    await tester.enterText(searchField, 'Mu');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<TextField>()
          ?.key,
      const Key('form-iv-category-search'),
    );

    // Clear query so full list returns, then ArrowDown jumps to grid item 0.
    await tester.enterText(searchField, '');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(focusedCardCategory(), FormIVSelectionScreen.allFilterLabel);

    // End jumps to offscreen last card ("Other IPC"); Home returns to "All".
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(focusedCardCategory(), 'Other IPC');

    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    expect(focusedCardCategory(), FormIVSelectionScreen.allFilterLabel);

    // Move to "Murder" and press Enter to open it.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focusedCardCategory(), 'Murder');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Murder'), findsWidgets);
  });

  testWidgets('Form VI supports arrow navigation and search up/down',
      (tester) async {
    CaseService().setFormTabsCache('6', [
      for (final c in const [
        'Prohibition',
        'Gambling',
        'NDPS',
        'Arms Act',
        'M.V. Act',
      ])
        {'tab_name': c},
    ]);

    await pumpDesktop(
      tester,
      const FormVISelectionScreen(mode: FormVISelectionMode.browse),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'grid_item_0',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'grid_item_4',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'grid_item_0',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<TextField>()
          ?.key,
      const Key('form-vi-category-search'),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'grid_item_0',
    );
  });

  testWidgets(
      'CategorySubtabsScreen and ModuleTabsScreen support arrow + Enter',
      (tester) async {
    await pumpDesktop(
      tester,
      const CategorySubtabsScreen(
        title: 'Property Offences',
        subtabs: [
          ('Theft', Icons.shopping_bag_outlined),
          ('Robbery', Icons.warning_amber_rounded),
          ('Dacoity', Icons.groups_rounded),
          ('Chain Snatching', Icons.bolt_rounded),
        ],
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focusedCardCategory(), 'Theft');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focusedCardCategory(), 'Robbery');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(focusedCardCategory(), 'Theft');

    await pumpDesktop(
      tester,
      ModuleTabsScreen(
        title: 'Modules',
        tabs: [
          ('One', Icons.looks_one, (_) => const Scaffold(body: Text('Page 1'))),
          ('Two', Icons.looks_two, (_) => const Scaffold(body: Text('Page 2'))),
          ('Three', Icons.looks_3, (_) => const Scaffold(body: Text('Page 3'))),
        ],
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focusedCardCategory(), 'One');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focusedCardCategory(), 'Two');

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Page 2'), findsOneWidget);
  });

  testWidgets('GridKeyboardController handles jagged last row and exitTopFocus',
      (tester) async {
    final controller = GridKeyboardController();
    final topSearch = FocusNode(debugLabel: 'dashboard_search');
    int? activated;
    addTearDown(() {
      controller.dispose();
      topSearch.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onKeyEvent: (_, e) => controller.handleKeyEvent(
              e,
              exitTopFocus: topSearch,
              onActivate: (i) => activated = i,
            ),
            child: Column(
              children: [
                TextField(focusNode: topSearch),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      controller.updateMetrics(itemCount: 6, crossAxisCount: 4);
                      return GridView.builder(
                        itemCount: 6,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                        ),
                        itemBuilder: (_, i) => InkWell(
                          focusNode: controller.focusNodeFor(i),
                          onTap: () => activated = i,
                          child: Text('Tile $i'),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Focus tile 3 (row 0, col 3). ArrowDown on a 6-item, 4-col grid clamps to 5.
    controller.focusNodeFor(3).requestFocus();
    await tester.pump();
    expect(controller.activeIndex, 3);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(controller.activeIndex, 5);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(activated, 5);

    // Move up to row 0 (index 1) then up to topSearch.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(controller.activeIndex, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(topSearch.hasFocus, isTrue);
  });

  testWidgets('StandaloneSelectionScreen supports arrow + Enter navigation',
      (tester) async {
    await pumpDesktop(
      tester,
      const StandaloneSelectionScreen(readOnly: true),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'grid_item_0');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'grid_item_1');

    // 1366px width => 5 cols on StandaloneSelectionScreen
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'grid_item_6');
  });

  testWidgets('MyCasesPillsLandingView supports arrow + Enter navigation',
      (tester) async {
    await pumpDesktop(
      tester,
      const Scaffold(
        body: SingleChildScrollView(
          child: MyCasesPillsLandingView(records: []),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'grid_item_0');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    // 1366px width => 4 cols
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'grid_item_4');

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('RTI'), findsWidgets);
  });

  testWidgets(
      'FormIVStatusTabBar and SubTabHost support left/right arrow switching',
      (tester) async {
    var selected = FormIVStatusTab.total;
    await pumpDesktop(
      tester,
      Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => FormIVStatusTabBar(
            selectedTab: selected,
            totalCount: 5,
            pendingCount: 3,
            disposalCount: 2,
            onTabChanged: (t) => setState(() => selected = t),
          ),
        ),
      ),
    );

    // Focus the first status tab ("Total Cases") and arrow right -> Pending
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(selected, FormIVStatusTab.pending);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(selected, FormIVStatusTab.disposal);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(selected, FormIVStatusTab.pending);

    // SubTabHost strip left/right
    await pumpDesktop(
      tester,
      SubTabHost(
        tabs: [
          SubTab(
            'Tab A',
            Icons.looks_one,
            (ctx) => Scaffold(
              appBar: AppBar(bottom: SubTabHost.appBarBottom(ctx)),
              body: const Text('Body A'),
            ),
          ),
          SubTab(
            'Tab B',
            Icons.looks_two,
            (ctx) => Scaffold(
              appBar: AppBar(bottom: SubTabHost.appBarBottom(ctx)),
              body: const Text('Body B'),
            ),
          ),
        ],
      ),
    );

    expect(find.text('Body A'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('Body B'), findsOneWidget);
  });

  testWidgets('ModernDateFilterCalendar supports 7-col arrow + Enter',
      (tester) async {
    DateTimeRange? pickedRange;
    await pumpDesktop(
      tester,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: ModernDateFilterCalendar(
            selectedDateRange: null,
            onDateRangeChanged: (r) => pickedRange = r,
          ),
        ),
      ),
    );

    await tester.tap(find.byType(ModernDateFilterCalendar));
    await tester.pumpAndSettle();

    // Focus day 1 inside the popover, then test ArrowRight -> ArrowLeft -> Enter.
    final day1InkWell = tester.widget<InkWell>(
      find.ancestor(of: find.text('1').first, matching: find.byType(InkWell)),
    );
    day1InkWell.focusNode!.requestFocus();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'grid_item_0');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'grid_item_1');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'grid_item_0');

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(pickedRange, isNotNull);
  });

  testWidgets('GridKeyboardController supports 1-column variable-height lists',
      (tester) async {
    final controller = GridKeyboardController();
    final scroll = ScrollController();
    int? activated;
    addTearDown(() {
      controller.dispose();
      scroll.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              controller.updateMetrics(
                itemCount: 30,
                crossAxisCount: 1,
                scrollController: scroll,
              );
              return Focus(
                skipTraversal: true,
                canRequestFocus: false,
                onKeyEvent: (_, e) => controller.handleKeyEvent(
                  e,
                  onActivate: (i) => activated = i,
                ),
                child: ListView.builder(
                  controller: scroll,
                  itemCount: 30,
                  itemBuilder: (_, i) => Focus(
                    focusNode: controller.focusNodeFor(i),
                    child: SizedBox(height: 80, child: Text('Row $i')),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    controller.focusNodeFor(0).requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(controller.activeIndex, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(controller.activeIndex, 29);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(activated, 29);

    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    expect(controller.activeIndex, 0);
  });

  testWidgets(
      'AboutAppScreen renders cleanly on phone & web and supports arrow nav',
      (tester) async {
    // Phone layout (390x844)
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: AboutAppScreen()));
    await tester.pump();
    expect(find.text('PMS — Police Management System'), findsOneWidget);
    expect(find.text('Monthly Records'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Desktop/web layout (1366x768) + 2x2 arrow navigation
    await pumpDesktop(tester, const AboutAppScreen());
    expect(find.text('Developer & Support'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'grid_item_0');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'grid_item_2');
    expect(tester.takeException(), isNull);
  });
}
