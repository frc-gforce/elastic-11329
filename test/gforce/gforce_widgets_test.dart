import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:elastic_dashboard/gforce/gforce_widgets.dart';
import 'package:elastic_dashboard/gforce/season.dart';
import 'package:elastic_dashboard/gforce/team_widget_list.dart';
import 'package:elastic_dashboard/services/nt4_client.dart';
import 'package:elastic_dashboard/services/nt4_type.dart';
import 'package:elastic_dashboard/services/nt_widget_registry.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/nt_widget.dart';
import '../test_util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const Map<String, dynamic> shift2 = {
    'Match/Time': 97.0,
    'Match/Phase': 'SHIFT 2',
    'Match/PhaseIndex': 3,
    'Match/PhaseTimeLeft': 17.0,
    'Match/Timeline': [true, true, true, false, true, false, true],
    'Match/ScheduleKnown': true,
    'Match/Alliance': 'Blue',
    'Match/FirstInactive': 'Red',
    'Match/WonAuto': false,
    'Hub/Active': false,
    'Hub/OpponentActive': true,
    'Hub/CanScore': false,
    'Hub/Warning': false,
    'Hub/ChangeIn': 17.0,
    'Hub/Message': 'HOLD',
    'Robot/Mode': 'Teleop',
    'Robot/Battery': 12.5,
    'Shooter/HubDistance': 3.7,
    'Motors/Names': ['Shooter', 'Feed'],
    'Motors/Connected': [true, false],
    'Checks/Names': ['Driver Station'],
    'Checks/Pass': [true],
  };

  Future<void> pump(
    WidgetTester tester,
    String type,
    Size size,
    Map<String, dynamic> values, {
    bool connected = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final model = NTWidgetRegistry.buildNTModelFromType(
      connected
          ? createMockOnlineNT4(
              virtualTopics: [
                for (final key in values.keys)
                  NT4Topic(
                    name: '/GForce/$key',
                    type: NT4Type.string(),
                    properties: {},
                  ),
              ],
              virtualValues: {
                for (final entry in values.entries)
                  '/GForce/${entry.key}': entry.value,
              },
            )
          : createMockOfflineNT4(),
      preferences,
      null,
      type,
      '/GForce',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox.fromSize(
              size: size,
              child: ChangeNotifierProvider<NTWidgetModel>.value(
                value: model,
                child: NTWidgetRegistry.buildNTWidgetFromModel(model)!,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  void selectSeason(int year) => Seasons.current.value = Seasons.byYear(year)!;

  setUpAll(Seasons.load);
  setUp(() => selectSeason(2026));
  tearDownAll(Seasons.reset);

  testWidgets('Every widget fits its smallest size in every state', (
    tester,
  ) async {
    final List<String> problems = [];
    for (final int year in [2026, 2027]) {
      selectSeason(year);
      for (final (String type, _, _) in TeamWidgetList.widgets) {
        final Size size = switch (type) {
          GForceHeader.widgetType => const Size(1240, 80),
          GForceMatchClock.widgetType => const Size(240, 88),
          GForceShiftClock.widgetType ||
          GForceMotors.widgetType ||
          GForceGameInfo.widgetType => const Size(368, 210),
          _ => const Size(240, 210),
        };
        for (final (values, connected) in [
          (shift2, true),
          (const <String, dynamic>{}, true),
          (const <String, dynamic>{}, false),
        ]) {
          await pump(tester, type, size, values, connected: connected);
          final Object? error = tester.takeException();
          if (error != null) {
            problems.add(
              '$type $year connected=$connected data=${values.isNotEmpty}: $error',
            );
          }
        }
      }
    }
    await tester.pumpWidget(const SizedBox());
    expect(problems, isEmpty);
  });

  testWidgets('Header tells a missing robot from missing robot code', (
    tester,
  ) async {
    const Size size = Size(1240, 80);
    await pump(tester, GForceHeader.widgetType, size, {}, connected: false);
    expect(find.text('NO ROBOT'), findsOneWidget);

    await pump(tester, GForceHeader.widgetType, size, {});
    expect(find.text('NO DATA'), findsOneWidget);

    await pump(tester, GForceHeader.widgetType, size, shift2);
    expect(find.text('TELEOP'), findsOneWidget);
  });

  testWidgets('Motors says why it is empty', (tester) async {
    await pump(tester, GForceMotors.widgetType, const Size(500, 400), {});
    expect(find.textContaining('sends no G-Force data'), findsOneWidget);
    expect(find.textContaining('OK'), findsNothing);

    await pump(tester, GForceMotors.widgetType, const Size(500, 400), shift2);
    expect(find.text('1 DISCONNECTED'), findsOneWidget);
  });

  testWidgets('Game info follows the season', (tester) async {
    const Size size = Size(600, 340);
    selectSeason(2026);
    await pump(tester, GForceGameInfo.widgetType, size, shift2);
    expect(find.text('2026 REBUILT'), findsOneWidget);
    expect(find.text('WE LOST AUTO'), findsOneWidget);
    expect(find.text('OUR HUB OFF'), findsNWidgets(2));
    expect(find.text('17s'), findsOneWidget);

    selectSeason(2027);
    await pump(tester, GForceGameInfo.widgetType, size, shift2);
    expect(find.text('2027 BIOCORE'), findsOneWidget);
    expect(find.textContaining('HUB'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Match clock works with and without a schedule', (tester) async {
    const Size size = Size(400, 300);
    selectSeason(2026);
    await pump(tester, GForceMatchClock.widgetType, size, shift2);
    expect(find.text('1:37'), findsOneWidget);
    expect(find.text('SHIFT 2'), findsOneWidget);

    selectSeason(2027);
    await pump(tester, GForceMatchClock.widgetType, size, shift2);
    expect(find.text('1:37'), findsOneWidget);
    expect(find.text('TELEOP'), findsOneWidget);
  });

  testWidgets('Hub timer counts to the next change', (tester) async {
    selectSeason(2026);
    await pump(tester, GForceHubTimer.widgetType, const Size(400, 300), shift2);
    expect(find.text('17'), findsOneWidget);
    expect(find.text('UNTIL HUB ON'), findsOneWidget);
    expect(find.text('Then ON for 25s'), findsOneWidget);
  });
}
