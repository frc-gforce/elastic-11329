import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:elastic_dashboard/gforce/gforce_widgets.dart';
import 'package:elastic_dashboard/gforce/season.dart';
import 'package:elastic_dashboard/gforce/season_menu.dart';
import 'package:elastic_dashboard/pages/dashboard_page.dart';
import 'package:elastic_dashboard/services/field_images.dart';
import 'package:elastic_dashboard/services/nt_widget_registry.dart';
import 'package:elastic_dashboard/services/settings.dart';
import '../test_util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences preferences;
  late DashboardPageViewModel model;

  setUpAll(() async {
    await FieldImages.loadFields('assets/fields/');
    await Seasons.load();
    NTWidgetRegistry.ensureInitialized();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    await Seasons.init(preferences);
    model = DashboardPageViewModelImpl(
      ntConnection: createMockOfflineNT4(),
      preferences: preferences,
      version: '0.0.0.0',
      updateChecker: createMockUpdateChecker(),
    );
  });
  tearDown(() => Seasons.reset(unload: false));
  tearDownAll(Seasons.reset);

  Future<void> pumpPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: DashboardPage(model: model)));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.byType(SeasonMenu));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(label).last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('Choosing a season switches the dashboard', (tester) async {
    await pumpPage(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('2027 BIOCORE'), findsWidgets);
    expect(find.byType(GForceMatchClock), findsWidgets);
    expect(find.byType(GForceHubTimer), findsNothing);
    expect(model.hasUnsavedChanges(), isFalse);

    await choose(tester, '2026 REBUILT');
    expect(tester.takeException(), isNull);
    expect(Seasons.current.value.year, 2026);
    expect(find.byType(GForceHubTimer), findsWidgets);
    expect(model.hasUnsavedChanges(), isFalse);

    await choose(tester, '2027 BIOCORE (pre-kickoff)');
    expect(Seasons.current.value.year, 2027);
    expect(find.byType(GForceHubTimer), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Asks before leaving unsaved changes', (tester) async {
    await pumpPage(tester);
    model.tabData.removeLast();
    expect(model.hasUnsavedChanges(), isTrue);

    await choose(tester, '2026 REBUILT');
    expect(find.text('Unsaved Changes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(Seasons.current.value.year, 2027);

    await tester.pump(const Duration(milliseconds: 300));
    await choose(tester, '2026 REBUILT');
    await tester.tap(find.text('Save'));
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(Seasons.current.value.year, 2026);

    await choose(tester, '2027 BIOCORE (pre-kickoff)');
    expect(model.tabData.length, 2);
    expect(preferences.getString(PrefKeys.layout), isNotNull);
    await tester.pumpWidget(const SizedBox());
  });
}
