import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:elastic_dashboard/gforce/season.dart';
import 'package:elastic_dashboard/services/field_images.dart';
import 'package:elastic_dashboard/services/nt_widget_registry.dart';
import 'package:elastic_dashboard/services/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SharedPreferences> preferences([
    Map<String, Object> values = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  List<String> tabTypes(String? layout) => [
    for (final tab in jsonDecode(layout!)['tabs'])
      for (final container in tab['grid_layout']['containers'])
        container['type'] as String,
  ];

  setUp(Seasons.reset);
  tearDown(Seasons.reset);

  test('First launch selects the newest season and its layout', () async {
    final prefs = await preferences({'layout': '{"tabs": []}'});
    await Seasons.init(prefs);

    expect(Seasons.all.map((s) => s.year), [2027, 2026]);
    expect(Seasons.current.value.label, '2027 BIOCORE');
    expect(Seasons.layoutIsBuiltIn, isTrue);
    expect(
      prefs.getString(PrefKeys.layout),
      Seasons.current.value.layout,
    );
    // The layout from before is not lost
    expect(prefs.getString('gforce_layout_backup_0'), '{"tabs": []}');
  });

  test('Each season keeps its own layout', () async {
    final prefs = await preferences();
    await Seasons.init(prefs);
    await prefs.setString(PrefKeys.layout, 'my 2027 layout');

    await Seasons.switchTo(prefs, Seasons.byYear(2026)!);
    expect(Seasons.current.value.year, 2026);
    expect(
      tabTypes(prefs.getString(PrefKeys.layout)),
      contains('G-Force Hub Timer'),
    );
    await prefs.setString(PrefKeys.layout, 'my 2026 layout');

    await Seasons.switchTo(prefs, Seasons.byYear(2027)!);
    expect(prefs.getString(PrefKeys.layout), 'my 2027 layout');
    expect(Seasons.layoutIsBuiltIn, isFalse);

    // Restarting the app keeps the selection
    await Seasons.switchTo(prefs, Seasons.byYear(2026)!);
    Seasons.reset();
    await Seasons.init(prefs);
    expect(Seasons.current.value.year, 2026);
    expect(prefs.getString(PrefKeys.layout), 'my 2026 layout');
  });

  test('A newer built-in layout replaces the saved one once', () async {
    final prefs = await preferences({
      'gforce_season': 2026,
      'gforce_layout_version_2026': 0,
      'layout': 'old layout',
    });
    await Seasons.init(prefs);
    expect(
      prefs.getString(PrefKeys.layout),
      Seasons.byYear(2026)!.layout,
    );
    expect(prefs.getString('gforce_layout_backup_2026'), 'old layout');

    await prefs.setString(PrefKeys.layout, 'edited');
    Seasons.reset();
    await Seasons.init(prefs);
    expect(prefs.getString(PrefKeys.layout), 'edited');
  });

  test('Reset puts the built-in layout back', () async {
    final prefs = await preferences();
    await Seasons.init(prefs);
    await prefs.setString(PrefKeys.layout, 'edited');
    await Seasons.resetLayout(prefs);
    expect(prefs.getString(PrefKeys.layout), Seasons.current.value.layout);
    expect(prefs.getString('gforce_layout_backup_2027'), 'edited');
  });

  test('Season files are consistent', () async {
    await Seasons.load();
    await FieldImages.loadFields('assets/fields/');
    NTWidgetRegistry.ensureInitialized();

    for (final season in Seasons.all) {
      expect(FieldImages.hasField(season.fieldGame!), isTrue);
      for (final type in tabTypes(season.layout)) {
        expect(NTWidgetRegistry.isRegistered(type), isTrue, reason: type);
      }
      // No gaps between the phases of a period
      for (final period in ['auto', 'teleop']) {
        final phases = season.phases.where((p) => p.period == period).toList();
        for (int i = 1; i < phases.length; i++) {
          expect(phases[i].start, phases[i - 1].end);
        }
        if (phases.isNotEmpty) expect(phases.last.end, 0);
      }
      // Widgets don't overlap or leave the 15 x 6 grid
      for (final tab in jsonDecode(season.layout!)['tabs']) {
        final Set<(int, int)> used = {};
        for (final c in tab['grid_layout']['containers']) {
          for (int x = c['x'] ~/ 128; x < (c['x'] + c['width']) ~/ 128; x++) {
            for (int y = c['y'] ~/ 128; y < (c['y'] + c['height']) / 128; y++) {
              expect(used.add((x, y)), isTrue, reason: '${c['title']} $x,$y');
              expect(x < 15 && y < 6, isTrue, reason: '${c['title']}');
            }
          }
        }
      }
    }
  });

  test('Field images have blue on the left', () async {
    await Seasons.load();
    await FieldImages.loadFields('assets/fields/');
    for (final season in Seasons.all) {
      final field = FieldImages.fields.firstWhere(
        (f) => f.game == season.fieldGame,
      );
      final data = await rootBundle.load(field.jsonData['field-image']);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: 400,
      );
      final image = (await codec.getNextFrame()).image;
      final Uint8List pixels = (await image.toByteData())!.buffer.asUint8List();
      int blueLeft = 0;
      for (int i = 0; i < pixels.length; i += 4) {
        final int red = pixels[i], green = pixels[i + 1], blue = pixels[i + 2];
        final int side = (i ~/ 4) % image.width < image.width / 2 ? 1 : -1;
        if (blue > 110 && blue > red * 1.7 && blue > green * 1.4) {
          blueLeft += side;
        } else if (red > 110 && red > blue * 1.9 && red > green * 1.9) {
          blueLeft -= side;
        }
      }
      expect(blueLeft, greaterThan(50), reason: season.label);
    }
  });

  test('Phase lookup in REBUILT', () async {
    await Seasons.load();
    final season = Seasons.byYear(2026)!;
    String? name(String period, double t) => season.phaseAt(period, t)?.name;

    expect(name('auto', 20), 'AUTO');
    expect(name('auto', 0), 'AUTO');
    expect(name('teleop', 140), 'TRANSITION');
    expect(name('teleop', 130.1), 'TRANSITION');
    expect(name('teleop', 130), 'SHIFT 1');
    expect(name('teleop', 100), 'SHIFT 2');
    expect(name('teleop', 30), 'END GAME');
    expect(name('teleop', 0), 'END GAME');
    expect(name('teleop', -1), null);
  });
}
