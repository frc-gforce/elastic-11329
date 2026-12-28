import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:elastic_dashboard/gforce/gforce_widgets.dart';
import 'package:elastic_dashboard/gforce/season.dart';
import 'package:elastic_dashboard/services/nt_connection.dart';
import 'package:elastic_dashboard/services/nt_widget_registry.dart';
import 'package:elastic_dashboard/widgets/draggable_containers/models/nt_widget_container_model.dart';
import 'package:elastic_dashboard/widgets/draggable_containers/models/widget_container_model.dart';
import 'package:elastic_dashboard/widgets/gesture/drag_listener.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/nt_widget.dart';

/// "G-Force" tab of the Add Widget dialog. Lists the team widgets that fit the
/// selected season; they can be placed before the robot is connected.
class TeamWidgetList extends StatelessWidget {
  final NTConnection ntConnection;
  final SharedPreferences preferences;
  final int gridIndex;
  final void Function(Offset globalPosition, WidgetContainerModel widget)
  onDragUpdate;
  final void Function(WidgetContainerModel widget) onDragEnd;
  final void Function() onRemoveWidget;

  const TeamWidgetList({
    super.key,
    required this.ntConnection,
    required this.preferences,
    required this.gridIndex,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onRemoveWidget,
  });

  /// Widget type, icon, and whether it only makes sense with hub shifts.
  static const List<(String, IconData, bool)> widgets = [
    (GForceHeader.widgetType, Icons.badge, false),
    (GForceMatchClock.widgetType, Icons.timer, false),
    (GForceGameInfo.widgetType, Icons.list_alt, false),
    (GForceHubTimer.widgetType, Icons.sports_basketball, true),
    (GForceShiftClock.widgetType, Icons.swap_horiz, true),
    (GForceShooter.widgetType, Icons.gps_fixed, true),
    (GForceMotors.widgetType, Icons.settings_input_component, false),
    (GForceChecklist.widgetType, Icons.checklist, false),
  ];

  WidgetContainerModel _create(String type) {
    final NTWidgetModel model = NTWidgetRegistry.buildNTModelFromType(
      ntConnection,
      preferences,
      null,
      type,
      '/GForce',
    );
    return NTWidgetContainerModel(
      ntConnection: ntConnection,
      preferences: preferences,
      initialPosition: Rect.fromLTWH(
        0,
        0,
        NTWidgetRegistry.getDefaultWidth(model),
        NTWidgetRegistry.getDefaultHeight(model),
      ),
      title: type.replaceFirst('G-Force ', ''),
      childModel: model,
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      for (final (type, icon, hubOnly) in widgets)
        if (!hubOnly || Seasons.current.value.hubShifts)
          _TeamWidgetTile(
            key: ValueKey(type),
            title: type.replaceFirst('G-Force ', ''),
            icon: icon,
            gridIndex: gridIndex,
            builder: () => _create(type),
            onDragUpdate: onDragUpdate,
            onDragEnd: onDragEnd,
            onRemoveWidget: onRemoveWidget,
          ),
    ],
  );
}

class _TeamWidgetTile extends StatefulWidget {
  final String title;
  final IconData icon;
  final int gridIndex;
  final WidgetContainerModel Function() builder;
  final void Function(Offset globalPosition, WidgetContainerModel widget)
  onDragUpdate;
  final void Function(WidgetContainerModel widget) onDragEnd;
  final void Function() onRemoveWidget;

  const _TeamWidgetTile({
    super.key,
    required this.title,
    required this.icon,
    required this.gridIndex,
    required this.builder,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onRemoveWidget,
  });

  @override
  State<_TeamWidgetTile> createState() => _TeamWidgetTileState();
}

class _TeamWidgetTileState extends State<_TeamWidgetTile> {
  WidgetContainerModel? _dragging;

  void _cancelDrag() {
    final WidgetContainerModel? dragging = _dragging;
    if (dragging == null) return;
    dragging.unSubscribe();
    dragging.softDispose(deleting: true);
    dragging.dispose();
    widget.onRemoveWidget();
    _dragging = null;
  }

  @override
  void didUpdateWidget(_TeamWidgetTile oldWidget) {
    if (widget.gridIndex != oldWidget.gridIndex) _cancelDrag();
    super.didUpdateWidget(oldWidget);
  }

  @override
  void dispose() {
    _cancelDrag();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () {},
    child: DragListener(
      onDragStart: (details) {
        // Prevents 2 finger drags from dragging a widget
        if (_dragging != null || details.kind == PointerDeviceKind.trackpad) {
          return;
        }
        _dragging = widget.builder();
      },
      onDragUpdate: (details) {
        if (_dragging != null) {
          widget.onDragUpdate(details.globalPosition, _dragging!);
        }
      },
      onDragEnd: (details) {
        if (_dragging != null) {
          widget.onDragEnd(_dragging!);
          _dragging = null;
        }
      },
      child: ListTile(
        style: ListTileStyle.drawer,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20.0),
        leading: Icon(widget.icon),
        title: Text(widget.title),
      ),
    ),
  );
}
