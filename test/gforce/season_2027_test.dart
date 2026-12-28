import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:elastic_dashboard/gforce/field_origin.dart';
import 'package:elastic_dashboard/gforce/first_ds_interop.dart';
import 'package:elastic_dashboard/services/field_images.dart';
import 'package:elastic_dashboard/services/nt4_client.dart';
import 'package:elastic_dashboard/services/nt4_type.dart';
import 'package:elastic_dashboard/services/nt_connection.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/combo_box_chooser.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/field_widget/field_model.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/field_widget/field_painters.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/multi_topic/field_widget/field_widget.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/nt_widget.dart';
import '../test_util.dart';

NT4Topic topic(String name, [NT4Type? type]) =>
    NT4Topic(name: name, type: type ?? NT4Type.string(), properties: {});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  group('Chooser', () {
    test('reads and writes a WPILib 2027 Selectable', () {
      final Map<String, dynamic> values = {
        '/Auto/options': ['Left', 'Right'],
        '/Auto/default': 'Left',
        '/Auto/selected/value': 'Left',
      };
      final connection = createMockOnlineNT4(
        virtualTopics: [for (final name in values.keys) topic(name)],
        virtualValues: values,
      );
      final model = ComboBoxChooserModel(
        ntConnection: connection,
        preferences: preferences,
        topic: '/Auto',
      )..init();

      expect(model.previousActive, 'Left');
      model.publishSelectedValue('Right');
      expect(values['/Auto/selected/tune'], 'Right');
      expect(values.containsKey('/Auto/selected'), isFalse);
    });

    test('still writes a WPILib 2026 SendableChooser', () {
      final Map<String, dynamic> values = {
        '/Auto/options': ['Left', 'Right'],
        '/Auto/default': 'Left',
        '/Auto/active': 'Left',
      };
      final connection = createMockOnlineNT4(
        virtualTopics: [for (final name in values.keys) topic(name)],
        virtualValues: values,
      );
      final model = ComboBoxChooserModel(
        ntConnection: connection,
        preferences: preferences,
        topic: '/Auto',
      )..init();

      expect(model.previousActive, 'Left');
      model.publishSelectedValue('Right');
      expect(values['/Auto/selected'], 'Right');
    });
  });

  group('Field', () {
    NTConnection connection(List<double> pose, {String? table}) =>
        createMockOnlineNT4(
          virtualTopics: [
            topic('/Field/Robot', NT4Type.array(NT4Type.double())),
            if (table != null) topic(table),
          ],
          virtualValues: {'/Field/Robot': pose},
        );

    test('origin is detected from the robot', () {
      FieldOrigin origin(String table) =>
          FieldOrigin.auto.resolve(connection([0, 0, 0], table: table));
      expect(origin('/FMSInfo/FMSControlData'), FieldOrigin.blueWall);
      expect(origin('/DriverStation/ControlWord'), FieldOrigin.center);
    });

    /// Where the robot is drawn, from the field center, and its heading.
    Future<(Offset, double)> drawn(
      WidgetTester tester,
      List<double> pose,
      FieldOrigin origin,
    ) async {
      await tester.runAsync(() async {
        if (FieldImages.fields.isEmpty) {
          await FieldImages.loadFields('assets/fields/');
        }
        // Positions depend on the size of the loaded image
        final field = FieldImages.getFieldFromGame('Biocore')!;
        while (!field.fieldImageLoaded) {
          await Future.delayed(const Duration(milliseconds: 20));
        }
      });
      final model = FieldWidgetModel.fromJson(
        ntConnection: connection(pose),
        preferences: preferences,
        jsonData: {
          'topic': '/Field',
          'period': 0.1,
          'field_game': 'Biocore',
          'field_origin': origin.key,
        },
      )..init();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<NTWidgetModel>.value(
              value: model,
              child: const FieldWidget(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      final finder = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is RobotPainter,
      );
      final painter =
          tester.widget<CustomPaint>(finder).painter! as RobotPainter;
      final RenderBox box = tester.renderObject(finder);
      final field = painter.field;
      final Offset local = Offset(
        painter.center.dx +
            (painter.robotPose.dx * field.pixelsPerMeterHorizontal -
                    field.center.dx) *
                painter.scale,
        painter.center.dy +
            (field.center.dy -
                    painter.robotPose.dy * field.pixelsPerMeterVertical) *
                painter.scale,
      );
      final Offset ahead =
          local +
          Offset(cos(painter.robotAngle), -sin(painter.robotAngle)) * 10;
      final Offset center = tester.getCenter(find.byType(FieldWidget));
      final Offset at = box.localToGlobal(local);
      final Offset direction = box.localToGlobal(ahead) - at;
      return (at - center, direction.direction);
    }

    testWidgets('same spot from both origins', (tester) async {
      // Two meters from the blue wall, a meter below the middle, facing red
      final (corner, cornerHeading) = await drawn(tester, [
        2.0,
        3.035,
        0.0,
      ], FieldOrigin.blueWall);
      final (middle, middleHeading) = await drawn(tester, [
        6.27,
        1.0,
        180.0,
      ], FieldOrigin.center);

      expect(corner.dx, lessThan(0), reason: 'blue is on the left');
      expect(corner.dy, greaterThan(0));
      expect((corner - middle).distance, lessThan(1.5));
      expect(cos(cornerHeading), closeTo(1, 0.01));
      expect(cos(middleHeading), closeTo(1, 0.01));
    });
  });

  test('FIRST Driver Station interop', () async {
    HttpOverrides.global = null;
    final server = await HttpServer.bind('127.0.0.1', 0);
    final sockets = server
        .transform(WebSocketTransformer())
        .asBroadcastStream();
    unawaited(
      sockets.first.then((socket) async {
        socket.add('not json');
        socket.add('{"robotIp": "0.0.0.0", "dockedHeight": 0}');
        socket.add('{"robotIp": "10.113.29.2", "dockedHeight": 240}');
        await Future.delayed(const Duration(milliseconds: 200));
        await socket.close();
      }),
    );

    final List<Object?> events = [];
    final done = Completer<void>();
    final client = FirstDSInteropClient(
      uri: Uri.parse('ws://127.0.0.1:${server.port}'),
      onConnect: () => events.add('connected'),
      onNewIPAnnounced: events.add,
      onDockedHeightChanged: events.add,
      onDisconnect: () {
        events.add('disconnected');
        done.complete();
      },
    );
    await done.future.timeout(const Duration(seconds: 10));
    client.dispose();
    await server.close(force: true);

    expect(events, [
      'connected',
      null,
      '10.113.29.2',
      240,
      null,
      'disconnected',
    ]);
  });
}
