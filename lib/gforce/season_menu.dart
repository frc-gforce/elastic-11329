import 'package:flutter/material.dart';

import 'package:elastic_dashboard/gforce/season.dart';

/// Menu bar button that shows the selected season and switches it.
class SeasonMenu extends StatelessWidget {
  final ButtonStyle style;
  final void Function(Season season) onSelected;

  const SeasonMenu({super.key, required this.style, required this.onSelected});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: Seasons.current,
    builder: (context, current, _) => SubmenuButton(
      style: style,
      leadingIcon: const Icon(Icons.calendar_month),
      menuChildren: [
        for (final Season season in Seasons.all)
          MenuItemButton(
            style: style,
            onPressed: () => onSelected(season),
            leadingIcon: Icon(
              season.year == current.year
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
            ),
            child: Text(
              season.released ? season.label : '${season.label} (pre-kickoff)',
            ),
          ),
      ],
      child: Text(current.label),
    ),
  );
}
