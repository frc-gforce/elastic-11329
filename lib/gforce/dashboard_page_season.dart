import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:elastic_dashboard/gforce/season.dart';
import 'package:elastic_dashboard/pages/dashboard_page.dart';
import 'package:elastic_dashboard/services/settings.dart';

mixin DashboardPageSeason on DashboardPageViewModel {
  @override
  void loadLayout() {
    super.loadLayout();
    _normalizeBuiltInLayout();
  }

  /// A built-in layout only lists the settings it changes. Saving it once with
  /// all of them avoids an "unsaved changes" warning nobody caused.
  void _normalizeBuiltInLayout() {
    if (!Seasons.layoutIsBuiltIn) return;
    Seasons.layoutIsBuiltIn = false;
    preferences.setString(PrefKeys.layout, jsonEncode(toJson()));
  }

  @override
  Future<void> selectSeason(BuildContext context, Season season) async {
    if (season.year == Seasons.current.value.year) return;

    if (hasUnsavedChanges()) {
      final bool? save = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Unsaved Changes'),
          content: Text(
            'Save your changes to the ${Seasons.current.value.label} layout before switching to ${season.label}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Save'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Discard'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
      if (save == null) return;
      if (save) {
        await preferences.setString(PrefKeys.layout, jsonEncode(toJson()));
      }
    }

    await Seasons.switchTo(preferences, season);
    _reloadLayout();
  }

  @override
  Future<void> resetSeasonLayout() async {
    await Seasons.resetLayout(preferences);
    _reloadLayout();
  }

  void _reloadLayout() {
    currentTabIndex = 0;
    clearLayout();
    loadLayout();
    notifyListeners();
  }
}
