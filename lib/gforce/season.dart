import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:collection/collection.dart';
import 'package:dot_cast/dot_cast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:elastic_dashboard/services/log.dart';
import 'package:elastic_dashboard/services/settings.dart';

/// One part of a match (AUTO, a shift, END GAME...), in match-clock seconds.
class SeasonPhase {
  final String name;

  /// `auto` or `teleop`.
  final String period;
  final double start;
  final double end;

  /// Hub-shift seasons only: both hubs count in this phase.
  final bool both;

  const SeasonPhase({
    required this.name,
    required this.period,
    required this.start,
    required this.end,
    this.both = false,
  });

  SeasonPhase.fromJson(Map<String, dynamic> json)
    : name = json['name'],
      period = json['period'],
      start = (json['start'] as num).toDouble(),
      end = (json['end'] as num).toDouble(),
      both = tryCast(json['both']) ?? false;

  double get length => start - end;

  String get range => '${_clock(start)} – ${_clock(end)}';

  static String _clock(double seconds) {
    int total = seconds.round();
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }
}

/// An FRC season, described by `assets/seasons/<year>.json`.
/// See docs/SEASONS.md for how to add or fill in one.
class Season {
  final int year;
  final String name;

  /// False until the game is revealed at kickoff.
  final bool released;
  final DateTime? kickoff;

  /// Field image to use, matches `game` in assets/fields/*.json.
  final String? fieldGame;

  /// See `FieldOrigin`. Only used when the robot doesn't tell us.
  final String fieldOrigin;

  /// Alternating active/inactive hubs (REBUILT).
  final bool hubShifts;
  final double? autoLength;
  final double? teleopLength;
  final List<SeasonPhase> phases;
  final List<String> rules;

  /// Bump when the built-in layout changes, so saved ones are replaced once.
  final int layoutVersion;

  /// The built-in layout, as layout JSON.
  final String? layout;

  const Season({
    required this.year,
    required this.name,
    this.released = false,
    this.kickoff,
    this.fieldGame,
    this.fieldOrigin = 'blue_wall',
    this.hubShifts = false,
    this.autoLength,
    this.teleopLength,
    this.phases = const [],
    this.rules = const [],
    this.layoutVersion = 0,
    this.layout,
  });

  Season.fromJson(Map<String, dynamic> json, {this.layout})
    : year = json['year'],
      name = json['name'],
      released = tryCast(json['released']) ?? true,
      kickoff = DateTime.tryParse(tryCast(json['kickoff']) ?? ''),
      fieldGame = tryCast(json['field_game']),
      fieldOrigin = tryCast(json['field_origin']) ?? 'blue_wall',
      hubShifts = tryCast(json['hub_shifts']) ?? false,
      autoLength = tryCast<num>(json['auto_length'])?.toDouble(),
      teleopLength = tryCast<num>(json['teleop_length'])?.toDouble(),
      phases = [
        for (final Object? phase in tryCast<List>(json['phases']) ?? [])
          SeasonPhase.fromJson(phase as Map<String, dynamic>),
      ],
      rules = (tryCast<List>(json['rules']) ?? []).whereType<String>().toList(),
      layoutVersion = tryCast(json['layout_version']) ?? 0;

  String get label => '$year $name';

  /// The phase at [time] seconds left in [period], or null if unknown.
  SeasonPhase? phaseAt(String period, double time) => phases.firstWhereOrNull(
    (p) =>
        p.period == period &&
        time <= p.start &&
        (time > p.end || p.end == 0 && time >= 0),
  );
}

/// The available seasons, the selected one, and each season's saved layout.
///
/// The selected season's layout always lives in [PrefKeys.layout] like in
/// stock Elastic; the layouts of the other seasons are kept aside.
class Seasons {
  static const String directory = 'assets/seasons/';

  static const String _currentKey = 'gforce_season';
  static String _layoutKey(int year) => 'gforce_layout_$year';
  static String _versionKey(int year) => 'gforce_layout_version_$year';
  static String _backupKey(int year) => 'gforce_layout_backup_$year';

  /// Newest first.
  static List<Season> all = [];

  static const Season _none = Season(year: 0, name: '');

  static final ValueNotifier<Season> current = ValueNotifier(_none);

  /// True after a built-in layout was put in [PrefKeys.layout].
  static bool layoutIsBuiltIn = false;

  static Season? byYear(int? year) =>
      all.firstWhereOrNull((season) => season.year == year);

  /// Loads the season files and selects the last used season (or the newest).
  static Future<void> init(SharedPreferences preferences) async {
    if (all.isEmpty) await load();
    if (all.isEmpty) return;

    final int? savedYear = preferences.getInt(_currentKey);
    final Season? saved = byYear(savedYear);
    if (saved == null) {
      // First launch, or the season was removed: keep whatever was there
      final String? layout = preferences.getString(PrefKeys.layout);
      if (layout != null) {
        await preferences.setString(_backupKey(savedYear ?? 0), layout);
      }
      await _select(preferences, all.first);
    } else if ((preferences.getInt(_versionKey(saved.year)) ?? 0) <
        saved.layoutVersion) {
      await _stash(preferences, saved);
      await _select(preferences, saved);
    } else {
      layoutIsBuiltIn = false;
      current.value = saved;
    }
    logger.info('Season: ${current.value.label}');
  }

  static Future<void> load() async {
    final AssetManifest manifest = await AssetManifest.loadFromAssetBundle(
      rootBundle,
    );
    final RegExp pattern = RegExp(r'^assets/seasons/\d{4}\.json$');
    final List<Season> seasons = [];
    for (final String file in manifest.listAssets().where(pattern.hasMatch)) {
      try {
        seasons.add(
          Season.fromJson(
            jsonDecode(await rootBundle.loadString(file)),
            layout: await rootBundle.loadString(
              file.replaceFirst('.json', '-layout.json'),
            ),
          ),
        );
      } catch (e, stack) {
        logger.error('Could not load season $file', e, stack);
      }
    }
    all = seasons.sorted((a, b) => b.year.compareTo(a.year));
  }

  /// Switches season: keeps the current layout for later and puts the new
  /// season's layout in [PrefKeys.layout].
  static Future<void> switchTo(
    SharedPreferences preferences,
    Season season,
  ) async {
    if (season.year == current.value.year) return;
    await _stash(preferences, current.value);
    await _select(preferences, season);
    logger.info('Switched to season ${season.label}');
  }

  /// Puts the built-in layout of the current season in [PrefKeys.layout].
  static Future<void> resetLayout(SharedPreferences preferences) async {
    final Season season = current.value;
    final String? layout = preferences.getString(PrefKeys.layout);
    if (layout != null) {
      await preferences.setString(_backupKey(season.year), layout);
    }
    await preferences.remove(_layoutKey(season.year));
    await _select(preferences, season);
  }

  static Future<void> _stash(
    SharedPreferences preferences,
    Season season,
  ) async {
    final String? layout = preferences.getString(PrefKeys.layout);
    if (layout != null) {
      await preferences.setString(_layoutKey(season.year), layout);
    }
  }

  static Future<void> _select(
    SharedPreferences preferences,
    Season season,
  ) async {
    String? layout = preferences.getString(_layoutKey(season.year));
    final int version = preferences.getInt(_versionKey(season.year)) ?? 0;

    if (layout != null && version < season.layoutVersion) {
      await preferences.setString(_backupKey(season.year), layout);
      layout = null;
    }
    layoutIsBuiltIn = layout == null;
    layout ??= season.layout;

    if (layout != null) {
      await preferences.setString(PrefKeys.layout, layout);
    } else {
      await preferences.remove(PrefKeys.layout);
    }
    await preferences.setInt(_versionKey(season.year), season.layoutVersion);
    await preferences.setInt(_currentKey, season.year);
    current.value = season;
  }

  @visibleForTesting
  static void reset({bool unload = true}) {
    if (unload) all = [];
    current.value = _none;
    layoutIsBuiltIn = false;
  }
}
