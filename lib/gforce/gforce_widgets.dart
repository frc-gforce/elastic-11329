// G-Force 11329 custom widgets.
//
// All widgets read the topics published by the robot class
// frc.robot.dashboard.GForceDashboard under the base topic (default "/GForce").

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:dot_cast/dot_cast.dart';
import 'package:provider/provider.dart';

import 'package:elastic_dashboard/gforce/season.dart';
import 'package:elastic_dashboard/services/nt4_client.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/nt_widget.dart';

// ----------------------------------------------------------------------------
// Team colors
// ----------------------------------------------------------------------------

class GForceColors {
  static const Color teal = Color(0xFF5A9A92);
  static const Color darkTeal = Color(0xFF41706B);
  static const Color red = Color(0xFFB5261A);
  static const Color orange = Color(0xFFD9531E);
  static const Color gold = Color(0xFFD4881E);
  static const Color lime = Color(0xFFA6C437);

  static const Color active = Color(0xFF2ECC71);
  static const Color inactive = Color(0xFF3A3F44);
  static const Color warning = Color(0xFFFFB300);
  static const Color bad = Color(0xFFE53935);

  static const Color redAlliance = Color(0xFFD32F2F);
  static const Color blueAlliance = Color(0xFF1E64C8);

  static Color alliance(String a) => a == 'Red'
      ? redAlliance
      : a == 'Blue'
      ? blueAlliance
      : Colors.grey.shade700;
}

// ----------------------------------------------------------------------------
// Shared model: subscribes to a list of sub-topics under the base topic
// ----------------------------------------------------------------------------

abstract class GForceModel extends MultiTopicNTWidgetModel {
  /// Sub-topics (relative to [topic]) this widget reads.
  List<String> get keys;

  final Map<String, NT4Subscription> _subs = {};

  @override
  List<NT4Subscription> get subscriptions => _subs.values.toList();

  GForceModel({
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.period,
  });

  GForceModel.fromJson({
    required super.ntConnection,
    required super.preferences,
    required super.jsonData,
  }) : super.fromJson();

  @override
  void initializeSubscriptions() {
    _subs.clear();
    for (String key in keys) {
      _subs[key] = ntConnection.subscribe('$topic/$key', super.period);
    }
  }

  /// Whether the robot ever sent anything this widget shows.
  bool get hasData => _subs.values.any((sub) => sub.value != null);

  Object? _v(String key) => _subs[key]?.value;

  double d(String key, [double fallback = 0]) {
    Object? v = _v(key);
    return v is num ? v.toDouble() : fallback;
  }

  bool b(String key, [bool fallback = false]) =>
      tryCast<bool>(_v(key)) ?? fallback;

  String s(String key, [String fallback = '']) =>
      tryCast<String>(_v(key)) ?? fallback;

  List<double> dl(String key) => (tryCast<List<Object?>>(_v(key)) ?? [])
      .whereType<num>()
      .map((e) => e.toDouble())
      .toList();

  List<bool> bl(String key) =>
      (tryCast<List<Object?>>(_v(key)) ?? []).whereType<bool>().toList();

  List<String> sl(String key) =>
      (tryCast<List<Object?>>(_v(key)) ?? []).whereType<String>().toList();
}

Widget _gforceBuilder<T extends GForceModel>(
  BuildContext context,
  Widget Function(BuildContext context, T model) builder, {
  bool needsData = false,
}) {
  T model = cast(context.watch<NTWidgetModel>());
  return ListenableBuilder(
    listenable: Listenable.merge([
      ...model.subscriptions,
      // Without data nothing else would rebuild when the robot connects
      model.ntConnection.ntConnected,
    ]),
    builder: (context, _) => needsData && !model.hasData
        ? _NoData(connected: model.ntConnection.isNT4Connected)
        : builder(context, model),
  );
}

/// Explains why a widget is empty.
class _NoData extends StatelessWidget {
  final bool connected;

  const _NoData({required this.connected});

  @override
  Widget build(BuildContext context) => _fit(
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          connected ? Icons.cloud_off : Icons.link_off,
          size: 34,
          color: connected ? GForceColors.warning : Colors.grey,
        ),
        const SizedBox(height: 6),
        Text(
          connected
              ? 'Connected, but the robot sends no G-Force data.\n'
                    'Deploy robot code that runs GForceDashboard.'
              : 'Robot not connected',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

String _formatTime(double seconds) {
  if (seconds < 0) return '--:--';
  int total = seconds.ceil();
  int m = total ~/ 60;
  int s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// Scales text to fit the widget instead of overflowing.
Widget _fit(Widget child, {Alignment alignment = Alignment.center}) =>
    FittedBox(fit: BoxFit.scaleDown, alignment: alignment, child: child);

class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;

  const _Pill(this.text, this.color, {this.icon});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.18),
      border: Border.all(color: color, width: 1.2),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

/// Pulses its child's opacity while [active] (used for hub warnings).
class _Pulse extends StatefulWidget {
  final bool active;
  final Widget child;

  const _Pulse({required this.active, required this.child});

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Pulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) =>
        Opacity(opacity: 1.0 - _controller.value * 0.6, child: child),
    child: widget.child,
  );
}

// ============================================================================
// 1. SHIFT CLOCK – can I shoot, and when does my shift end?
// ============================================================================

class GForceShiftClockModel extends GForceModel {
  @override
  String get type => GForceShiftClock.widgetType;

  @override
  List<String> get keys => const [
    'Match/Time',
    'Match/Phase',
    'Match/PhaseIndex',
    'Match/PhaseTimeLeft',
    'Match/Timeline',
    'Match/ScheduleKnown',
    'Match/Alliance',
    'Match/WonAuto',
    'Hub/Active',
    'Hub/OpponentActive',
    'Hub/CanScore',
    'Hub/Warning',
    'Hub/ChangeIn',
    'Hub/Message',
  ];

  GForceShiftClockModel({
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.period,
  });

  GForceShiftClockModel.fromJson({
    required super.ntConnection,
    required super.preferences,
    required super.jsonData,
  }) : super.fromJson();
}

class GForceShiftClock extends NTWidget {
  static const String widgetType = 'G-Force Shift Clock';

  const GForceShiftClock({super.key});

  // Teleop segments: transition, shift 1-4, end game (seconds).
  static const List<double> _segLengths = [10, 25, 25, 25, 25, 30];
  static const List<String> _segLabels = ['T', '1', '2', '3', '4', 'END'];

  @override
  Widget build(BuildContext context) =>
      _gforceBuilder<GForceShiftClockModel>(context, (context, m) {
        String phase = m.s('Match/Phase', 'DISCONNECTED');
        int phaseIndex = m.d('Match/PhaseIndex', 7).round();
        double matchTime = m.d('Match/Time', -1);
        double phaseLeft = m.d('Match/PhaseTimeLeft');
        double changeIn = m.d('Hub/ChangeIn', -1);
        bool active = m.b('Hub/Active');
        bool oppActive = m.b('Hub/OpponentActive');
        bool canScore = m.b('Hub/CanScore');
        bool warning = m.b('Hub/Warning');
        bool known = m.b('Match/ScheduleKnown', true);
        String message = m.s('Hub/Message', '—');
        String alliance = m.s('Match/Alliance', '?');
        List<bool> timeline = m.bl('Match/Timeline');
        bool disabled = phaseIndex >= 7;

        Color bannerColor;
        if (disabled) {
          bannerColor = GForceColors.inactive;
        } else if (warning) {
          bannerColor = GForceColors.warning;
        } else if (canScore && active) {
          bannerColor = GForceColors.active;
        } else if (canScore) {
          bannerColor = GForceColors.gold;
        } else {
          bannerColor = GForceColors.red;
        }
        if (!known && !disabled) bannerColor = GForceColors.darkTeal;

        Color allianceColor = GForceColors.alliance(alliance);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Phase + match clock
            Row(
              children: [
                Expanded(
                  child: _fit(
                    Row(
                      spacing: 6,
                      children: [
                        _Pill(phase, allianceColor, icon: Icons.flag),
                        if (!disabled && phaseIndex > 0 && phaseIndex < 7)
                          _Pill(
                            'ENDS IN ${phaseLeft.toStringAsFixed(1)}s',
                            GForceColors.teal,
                            icon: Icons.timer_outlined,
                          ),
                      ],
                    ),
                    alignment: Alignment.centerLeft,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _formatTime(matchTime),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Big banner
            Expanded(
              flex: 5,
              child: _Pulse(
                active: warning,
                child: Container(
                  decoration: BoxDecoration(
                    color: bannerColor,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: bannerColor.withValues(alpha: 0.5),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 3,
                        child: _fit(
                          Text(
                            message,
                            style: const TextStyle(
                              fontSize: 48,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ),
                      ),
                      if (!disabled && changeIn >= 0)
                        Expanded(
                          flex: 2,
                          child: _fit(
                            Text(
                              active
                                  ? 'HUB OFF IN ${changeIn.toStringAsFixed(1)}s'
                                  : 'HUB ON IN ${changeIn.toStringAsFixed(1)}s',
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            // Hub status
            Row(
              children: [
                Expanded(
                  child: _fit(
                    Row(
                      spacing: 10,
                      children: [
                        _HubDot(label: 'OUR HUB', on: active && !disabled),
                        _HubDot(label: 'OPPONENT', on: oppActive && !disabled),
                      ],
                    ),
                    alignment: Alignment.centerLeft,
                  ),
                ),
                if (m.b('Match/WonAuto') && known)
                  const _Pill(
                    'WON AUTO',
                    GForceColors.gold,
                    icon: Icons.emoji_events,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            // Timeline of the teleop shifts
            SizedBox(
              height: 26,
              child: _ShiftTimeline(
                timeline: timeline.length == 7
                    ? timeline.sublist(1)
                    : List.filled(6, true),
                current: phaseIndex - 1,
                phaseLeft: phaseLeft,
                lengths: _segLengths,
                labels: _segLabels,
                known: known,
              ),
            ),
          ],
        );
      });
}

class _HubDot extends StatelessWidget {
  final String label;
  final bool on;

  const _HubDot({required this.label, required this.on});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? GForceColors.active : GForceColors.inactive,
          boxShadow: on
              ? [const BoxShadow(color: GForceColors.active, blurRadius: 6)]
              : null,
        ),
      ),
      const SizedBox(width: 5),
      Text(
        '$label ${on ? 'ACTIVE' : 'OFF'}',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ],
  );
}

class _ShiftTimeline extends StatelessWidget {
  final List<bool> timeline;
  final int current; // 0..5, outside = none
  final double phaseLeft;
  final List<double> lengths;
  final List<String> labels;
  final bool known;

  const _ShiftTimeline({
    required this.timeline,
    required this.current,
    required this.phaseLeft,
    required this.lengths,
    required this.labels,
    required this.known,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (int i = 0; i < 6; i++)
        Expanded(
          flex: lengths[i].round(),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: !known && i >= 1 && i <= 4
                  ? GForceColors.darkTeal
                  : timeline[i]
                  ? GForceColors.active.withValues(
                      alpha: i == current ? 1 : 0.45,
                    )
                  : GForceColors.inactive.withValues(
                      alpha: i == current ? 1 : 0.7,
                    ),
              borderRadius: BorderRadius.circular(4),
              border: i == current
                  ? Border.all(color: Colors.white, width: 2)
                  : null,
            ),
            child: Stack(
              children: [
                if (i == current)
                  Positioned.fill(
                    child: FractionallySizedBox(
                      alignment: Alignment.centerRight,
                      widthFactor: (phaseLeft / lengths[i]).clamp(0.0, 1.0),
                      child: Container(color: Colors.black26),
                    ),
                  ),
                Center(
                  child: Text(
                    labels[i],
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

// ============================================================================
// 2. SHOOTER – hub distance, aim, flywheel
// ============================================================================

class GForceShooterModel extends GForceModel {
  @override
  String get type => GForceShooter.widgetType;

  @override
  List<String> get keys => const [
    'Shooter/HubDistance',
    'Shooter/MinDistance',
    'Shooter/MaxDistance',
    'Shooter/AngleError',
    'Shooter/NeededRPM',
    'Shooter/ActualRPM',
    'Shooter/InRange',
    'Shooter/Aimed',
    'Shooter/AtSpeed',
    'Shooter/InAllianceZone',
    'Hub/CanScore',
  ];

  GForceShooterModel({
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.period,
  });

  GForceShooterModel.fromJson({
    required super.ntConnection,
    required super.preferences,
    required super.jsonData,
  }) : super.fromJson();
}

class GForceShooter extends NTWidget {
  static const String widgetType = 'G-Force Shooter';

  const GForceShooter({super.key});

  @override
  Widget build(
    BuildContext context,
  ) => _gforceBuilder<GForceShooterModel>(context, (context, m) {
    double dist = m.d('Shooter/HubDistance');
    double minD = m.d('Shooter/MinDistance', 1.4);
    double maxD = m.d('Shooter/MaxDistance', 5.0);
    double angleErr = m.d('Shooter/AngleError');
    double needed = m.d('Shooter/NeededRPM');
    double actual = m.d('Shooter/ActualRPM');
    bool inRange = m.b('Shooter/InRange');
    bool aimed = m.b('Shooter/Aimed');
    bool atSpeed = m.b('Shooter/AtSpeed');
    bool canScore = m.b('Hub/CanScore');
    bool ready = inRange && aimed && canScore;

    const double scaleMax = 8.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Distance
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: _fit(
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: dist.toStringAsFixed(2),
                        style: TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w900,
                          color: inRange
                              ? GForceColors.active
                              : GForceColors.warning,
                        ),
                      ),
                      const TextSpan(
                        text: ' m to hub',
                        style: TextStyle(fontSize: 16),
                      ),
                    ],
                  ),
                ),
                alignment: Alignment.centerLeft,
              ),
            ),
            _Pill(
              ready ? 'READY' : 'NOT READY',
              ready ? GForceColors.active : GForceColors.bad,
              icon: ready ? Icons.check_circle : Icons.block,
            ),
          ],
        ),
        const SizedBox(height: 4),
        // Range bar
        SizedBox(
          height: 18,
          child: LayoutBuilder(
            builder: (context, c) {
              double w = c.maxWidth;
              double x(double v) => (v / scaleMax).clamp(0.0, 1.0) * w;
              return Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: GForceColors.inactive,
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  Positioned(
                    left: x(minD),
                    width: x(maxD) - x(minD),
                    top: 0,
                    bottom: 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: GForceColors.active.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ),
                  Positioned(
                    left: (x(dist) - 3).clamp(0.0, math.max(0.0, w - 6)),
                    top: 0,
                    bottom: 0,
                    width: 6,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Row(
          children: [
            const Text('0 m', style: TextStyle(fontSize: 10)),
            Expanded(
              child: _fit(
                Text(
                  'sweet spot ${minD.toStringAsFixed(1)}–${maxD.toStringAsFixed(1)} m',
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            ),
            Text('${scaleMax.toInt()} m', style: const TextStyle(fontSize: 10)),
          ],
        ),
        const Spacer(),
        // Flywheel
        Row(
          children: [
            const Icon(Icons.speed, size: 16),
            const SizedBox(width: 4),
            Text(
              '${actual.toStringAsFixed(0)} / ${needed.toStringAsFixed(0)} RPM',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(
            minHeight: 10,
            value: needed > 0 ? (actual / needed).clamp(0.0, 1.0) : 0.0,
            color: atSpeed ? GForceColors.active : GForceColors.orange,
            backgroundColor: GForceColors.inactive,
          ),
        ),
        const Spacer(),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            _Pill(
              'RANGE',
              inRange ? GForceColors.active : GForceColors.bad,
              icon: inRange ? Icons.check : Icons.close,
            ),
            _Pill(
              'AIM ${angleErr.toStringAsFixed(1)}°',
              aimed ? GForceColors.active : GForceColors.warning,
              icon: Icons.gps_fixed,
            ),
            _Pill(
              'FLYWHEEL',
              atSpeed ? GForceColors.active : GForceColors.inactive,
              icon: Icons.sync,
            ),
            _Pill(
              'HUB',
              canScore ? GForceColors.active : GForceColors.bad,
              icon: Icons.sports_basketball,
            ),
            if (m.b('Shooter/InAllianceZone'))
              const _Pill('IN ZONE', GForceColors.teal, icon: Icons.home),
          ],
        ),
      ],
    );
  }, needsData: true);
}

// ============================================================================
// 3. MOTORS – every motor: connected, output, RPM, current, temperature
// ============================================================================

class GForceMotorsModel extends GForceModel {
  @override
  String get type => GForceMotors.widgetType;

  @override
  List<String> get keys => const [
    'Motors/Names',
    'Motors/Output',
    'Motors/RPM',
    'Motors/Current',
    'Motors/Temperature',
    'Motors/Connected',
  ];

  GForceMotorsModel({
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.period,
  });

  GForceMotorsModel.fromJson({
    required super.ntConnection,
    required super.preferences,
    required super.jsonData,
  }) : super.fromJson();
}

class GForceMotors extends NTWidget {
  static const String widgetType = 'G-Force Motors';

  const GForceMotors({super.key});

  static Color _tempColor(double t) => t >= 80
      ? GForceColors.bad
      : t >= 60
      ? GForceColors.warning
      : GForceColors.active;

  static Color _currentColor(double a) => a >= 60
      ? GForceColors.bad
      : a >= 40
      ? GForceColors.warning
      : Colors.white70;

  @override
  Widget build(BuildContext context) => _gforceBuilder<GForceMotorsModel>(
    context,
    (context, m) {
      List<String> names = m.sl('Motors/Names');
      List<double> output = m.dl('Motors/Output');
      List<double> rpm = m.dl('Motors/RPM');
      List<double> current = m.dl('Motors/Current');
      List<double> temp = m.dl('Motors/Temperature');
      List<bool> connected = m.bl('Motors/Connected');
      int n = names.length;
      double at(List<double> l, int i) => i < l.length ? l[i] : 0;
      int disconnected = [
        for (int i = 0; i < n; i++)
          if (i < connected.length && !connected[i]) i,
      ].length;
      double totalCurrent = current.fold(0.0, (a, b) => a + b);

      const TextStyle header = TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.bold,
        color: Colors.white60,
      );
      const TextStyle cell = TextStyle(
        fontSize: 12,
        fontFeatures: [FontFeature.tabularFigures()],
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _fit(
                  _Pill(
                    disconnected == 0
                        ? 'ALL $n OK'
                        : '$disconnected DISCONNECTED',
                    disconnected == 0 ? GForceColors.active : GForceColors.bad,
                    icon: disconnected == 0 ? Icons.check : Icons.link_off,
                  ),
                  alignment: Alignment.centerLeft,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Total ${totalCurrent.toStringAsFixed(0)} A',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Row(
            children: [
              SizedBox(width: 16),
              Expanded(flex: 5, child: Text('MOTOR', style: header)),
              Expanded(flex: 4, child: Text('OUTPUT', style: header)),
              Expanded(
                flex: 3,
                child: Text('RPM', style: header, textAlign: TextAlign.right),
              ),
              Expanded(
                flex: 2,
                child: Text('AMPS', style: header, textAlign: TextAlign.right),
              ),
              Expanded(
                flex: 2,
                child: Text('°C', style: header, textAlign: TextAlign.right),
              ),
            ],
          ),
          const Divider(height: 6),
          Expanded(
            child: ListView.builder(
              itemCount: n,
              itemExtent: 22,
              itemBuilder: (context, i) {
                bool ok = i < connected.length ? connected[i] : false;
                double out = at(output, i).clamp(-1.0, 1.0);
                double t = at(temp, i);
                double a = at(current, i);
                return Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      margin: const EdgeInsets.only(right: 7),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ok ? GForceColors.active : GForceColors.bad,
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: Text(
                        names[i],
                        overflow: TextOverflow.ellipsis,
                        style: cell.copyWith(
                          color: ok ? null : GForceColors.bad,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _CenteredBar(value: out),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        at(rpm, i).toStringAsFixed(0),
                        style: cell,
                        textAlign: TextAlign.right,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        a.toStringAsFixed(1),
                        style: cell.copyWith(color: _currentColor(a)),
                        textAlign: TextAlign.right,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        t.toStringAsFixed(0),
                        style: cell.copyWith(
                          color: _tempColor(t),
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      );
    },
    needsData: true,
  );
}

/// Bar centered at 0 that fills left (negative) or right (positive).
class _CenteredBar extends StatelessWidget {
  final double value;

  const _CenteredBar({required this.value});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 8,
    child: LayoutBuilder(
      builder: (context, c) {
        double half = c.maxWidth / 2;
        double w = value.abs() * half;
        return Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                color: GForceColors.inactive,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Positioned(
              left: value >= 0 ? half : half - w,
              width: w,
              top: 0,
              bottom: 0,
              child: Container(
                color: value >= 0 ? GForceColors.teal : GForceColors.orange,
              ),
            ),
            Positioned(
              left: half - 0.5,
              width: 1,
              top: 0,
              bottom: 0,
              child: Container(color: Colors.white54),
            ),
          ],
        );
      },
    ),
  );
}

// ============================================================================
// 4. HEADER – team logo, alliance, robot mode, battery
// ============================================================================

class GForceHeaderModel extends GForceModel {
  @override
  String get type => GForceHeader.widgetType;

  @override
  List<String> get keys => const [
    'Match/Alliance',
    'Robot/Mode',
    'Robot/Battery',
    'Robot/BrownedOut',
    'Robot/CANUtilization',
    'Robot/Speed',
    'Robot/VisionTags',
    'Robot/FMSAttached',
    'Robot/MatchNumber',
    'Robot/EventName',
  ];

  GForceHeaderModel({
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.period,
  });

  GForceHeaderModel.fromJson({
    required super.ntConnection,
    required super.preferences,
    required super.jsonData,
  }) : super.fromJson();
}

class GForceHeader extends NTWidget {
  static const String widgetType = 'G-Force Header';
  static const String logoAsset = 'assets/gforce/logo_full.png';

  const GForceHeader({super.key});

  @override
  Widget build(
    BuildContext context,
  ) => _gforceBuilder<GForceHeaderModel>(context, (context, m) {
    bool connected = m.ntConnection.isNT4Connected;
    String alliance = m.s('Match/Alliance', '?');
    String mode = !connected
        ? 'NO ROBOT'
        : !m.hasData
        ? 'NO DATA'
        : m.s('Robot/Mode', '—');
    double battery = m.d('Robot/Battery');
    bool brownout = m.b('Robot/BrownedOut');
    double can = m.d('Robot/CANUtilization');
    double speed = m.d('Robot/Speed');
    int tags = m.d('Robot/VisionTags').round();
    bool fms = m.b('Robot/FMSAttached');
    int matchNumber = m.d('Robot/MatchNumber').round();
    String event = m.s('Robot/EventName');

    Color batteryColor = battery >= 12.3
        ? GForceColors.active
        : battery >= 11.5
        ? GForceColors.warning
        : GForceColors.bad;
    Color modeColor = switch (mode) {
      'Auto' => GForceColors.gold,
      'Teleop' => GForceColors.active,
      'Test' => GForceColors.teal,
      'E-STOP' => GForceColors.bad,
      'NO ROBOT' => GForceColors.bad,
      'NO DATA' => GForceColors.warning,
      _ => Colors.grey,
    };

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: LinearGradient(
          colors: [
            GForceColors.alliance(alliance).withValues(alpha: 0.35),
            Colors.transparent,
          ],
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Row(
        children: [
          Image.asset(
            logoAsset,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
          ),
          const SizedBox(width: 10),
          for (final tile in [
            _StatTile(
              Icons.shield,
              'ALLIANCE',
              alliance == '?' ? 'NONE' : alliance.toUpperCase(),
              GForceColors.alliance(alliance),
            ),
            _StatTile(Icons.smart_toy, 'MODE', mode.toUpperCase(), modeColor),
            _StatTile(
              Icons.battery_charging_full,
              brownout ? 'BROWNOUT!' : 'BATTERY',
              '${battery.toStringAsFixed(2)} V',
              brownout ? GForceColors.bad : batteryColor,
            ),
            _StatTile(
              Icons.cable,
              'CAN BUS',
              '${can.toStringAsFixed(0)}%',
              can > 90 ? GForceColors.bad : GForceColors.teal,
            ),
            _StatTile(
              Icons.directions_run,
              'SPEED',
              '${speed.toStringAsFixed(1)} m/s',
              GForceColors.teal,
            ),
            _StatTile(
              Icons.qr_code_2,
              'VISION',
              '$tags tags',
              tags > 0 ? GForceColors.active : Colors.grey,
            ),
            _StatTile(
              Icons.stadium,
              fms ? (event.isEmpty ? 'FMS' : event) : 'FMS',
              fms ? 'MATCH $matchNumber' : 'NOT CONNECTED',
              fms ? GForceColors.gold : Colors.grey,
            ),
          ])
            Expanded(child: tile),
        ],
      ),
    );
  });
}

/// One header stat: small label on top, big value below, colored accent bar.
class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatTile(this.icon, this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(8),
      border: Border(left: BorderSide(color: color, width: 4)),
    ),
    child: _fit(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
      alignment: Alignment.centerLeft,
    ),
  );
}

// ============================================================================
// 5. CHECKLIST – is the robot ready for the match?
// ============================================================================

class GForceChecklistModel extends GForceModel {
  @override
  String get type => GForceChecklist.widgetType;

  @override
  List<String> get keys => const [
    'Checks/Names',
    'Checks/Pass',
    'Checks/AllPass',
    'Auto/Selected',
    'Auto/HasStartPose',
    'Auto/StartDistance',
    'Auto/StartHeadingError',
  ];

  GForceChecklistModel({
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.period,
  });

  GForceChecklistModel.fromJson({
    required super.ntConnection,
    required super.preferences,
    required super.jsonData,
  }) : super.fromJson();
}

class GForceChecklist extends NTWidget {
  static const String widgetType = 'G-Force Checklist';

  const GForceChecklist({super.key});

  @override
  Widget build(
    BuildContext context,
  ) => _gforceBuilder<GForceChecklistModel>(context, (context, m) {
    List<String> names = m.sl('Checks/Names');
    List<bool> pass = m.bl('Checks/Pass');
    bool all = m.b('Checks/AllPass');
    String auto = m.s('Auto/Selected', '—');
    bool hasStart = m.b('Auto/HasStartPose');
    double startDist = m.d('Auto/StartDistance', -1);
    double startHeading = m.d('Auto/StartHeadingError', -1);
    int failing = [
      for (int i = 0; i < pass.length - 1; i++)
        if (!pass[i]) i,
    ].length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: all ? GForceColors.active : GForceColors.bad,
            borderRadius: BorderRadius.circular(8),
          ),
          child: _fit(
            Text(
              all
                  ? 'READY FOR MATCH'
                  : '$failing ISSUE${failing == 1 ? '' : 'S'}',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Auto: $auto',
          style: const TextStyle(fontWeight: FontWeight.bold),
          overflow: TextOverflow.ellipsis,
        ),
        if (hasStart && startDist >= 0)
          Text(
            'Start pose off by ${startDist.toStringAsFixed(2)} m / ${startHeading.toStringAsFixed(0)}°',
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
        const SizedBox(height: 4),
        Expanded(
          child: ListView.builder(
            itemCount: names.length,
            itemExtent: 22,
            itemBuilder: (context, i) {
              bool ok = i < pass.length && pass[i];
              bool infoOnly = i == names.length - 1;
              Color color = ok
                  ? GForceColors.active
                  : infoOnly
                  ? Colors.grey
                  : GForceColors.bad;
              return Row(
                children: [
                  Icon(
                    ok
                        ? Icons.check_circle
                        : (infoOnly ? Icons.info_outline : Icons.cancel),
                    size: 16,
                    color: color,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      names[i],
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: ok ? null : color),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }, needsData: true);
}

// ============================================================================
// Shared match-schedule math (mirrors frc.robot.dashboard.MatchShifts)
// ============================================================================

/// Teleop timer value at which each teleop segment starts:
/// transition, shift 1..4, end game. Timeline index = list index + 1.
const List<double> _teleopStarts = [140, 130, 105, 80, 55, 30];

/// Match-clock value where timeline segment [idx] (1..6) starts / ends.
double _segStart(int idx) => _teleopStarts[idx - 1];
double _segEnd(int idx) => idx < 6 ? _teleopStarts[idx] : 0;

/// Our-hub timeline [auto, transition, shift1..4, end game]; all on if unknown.
List<bool> _timelineOf(GForceModel m) {
  List<bool> tl = m.bl('Match/Timeline');
  return tl.length == 7 ? tl : List.filled(7, true);
}

/// First teleop segment of the run of equal hub states that contains [idx].
int _stretchFirst(List<bool> tl, int idx) {
  int j = idx;
  while (j > 1 && tl[j - 1] == tl[idx]) {
    j--;
  }
  return j;
}

/// Last teleop segment of the run of equal hub states that contains [idx].
int _stretchLast(List<bool> tl, int idx) {
  int j = idx;
  while (j < 6 && tl[j + 1] == tl[idx]) {
    j++;
  }
  return j;
}

// ============================================================================
// 6. HUB TIMER – big countdown until our hub turns on / off
// ============================================================================

class GForceHubTimerModel extends GForceModel {
  @override
  String get type => GForceHubTimer.widgetType;

  @override
  List<String> get keys => const [
    'Match/Time',
    'Match/PhaseIndex',
    'Match/PhaseTimeLeft',
    'Match/Timeline',
    'Match/ScheduleKnown',
    'Match/FirstInactive',
    'Hub/Active',
    'Hub/Warning',
    'Hub/CanScore',
    'Hub/ChangeIn',
  ];

  GForceHubTimerModel({
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.period,
  });

  GForceHubTimerModel.fromJson({
    required super.ntConnection,
    required super.preferences,
    required super.jsonData,
  }) : super.fromJson();
}

class GForceHubTimer extends NTWidget {
  static const String widgetType = 'G-Force Hub Timer';

  const GForceHubTimer({super.key});

  static String _seconds(double s) =>
      s < 10 ? s.toStringAsFixed(1) : s.ceil().toString();

  @override
  Widget build(BuildContext context) =>
      _gforceBuilder<GForceHubTimerModel>(context, (context, m) {
        int idx = m.d('Match/PhaseIndex', 7).round();
        double t = m.d('Match/Time', -1);
        double phaseLeft = m.d('Match/PhaseTimeLeft');
        double changeIn = m.d('Hub/ChangeIn', -1);
        bool active = m.b('Hub/Active');
        bool warning = m.b('Hub/Warning');
        bool canScore = m.b('Hub/CanScore');
        // Shift order comes from FMS game data; without it only the
        // "both hubs on" segments are certain.
        bool known =
            m.b('Match/ScheduleKnown', true) &&
            m.s('Match/FirstInactive', '?') != '?';
        List<bool> tl = _timelineOf(m);

        String title;
        String big;
        String sub;
        String next;
        double progress;
        Color color;

        if (idx >= 7 || t < 0) {
          title = 'OUR HUB';
          big = '--';
          sub = 'WAITING FOR MATCH';
          next = 'Starts when AUTO starts';
          progress = 0;
          color = GForceColors.inactive;
        } else if (idx == 0) {
          title = 'AUTO · BOTH HUBS ON';
          big = _seconds(t);
          sub = 'AUTO ENDS IN';
          next = 'Win AUTO → our hub is OFF in Shift 1';
          progress = t / 20.0;
          color = GForceColors.teal;
        } else if (!known) {
          title = idx == 6 ? 'END GAME · BOTH HUBS ON' : 'SHIFT ORDER UNKNOWN';
          big = _seconds(phaseLeft);
          sub = idx == 1
              ? 'SHIFT 1 IN'
              : idx == 6
              ? 'MATCH ENDS IN'
              : 'SHIFT ENDS IN';
          next = idx == 6
              ? 'Score and climb!'
              : 'No FMS game data – assume hub ON';
          progress = phaseLeft / (_segStart(idx) - _segEnd(idx));
          color = GForceColors.darkTeal;
        } else {
          int first = _stretchFirst(tl, idx);
          int last = _stretchLast(tl, idx);
          double start = _segStart(first);
          double end = _segEnd(last);
          progress = (t - end) / (start - end);
          color = warning
              ? GForceColors.warning
              : active
              ? GForceColors.active
              : canScore
              ? GForceColors.gold
              : GForceColors.bad;

          bool both = idx == 1 || idx == 6;
          title = both
              ? (idx == 6 ? 'END GAME · BOTH HUBS ON' : 'TRANSITION · BOTH ON')
              : active
              ? 'OUR HUB IS ON'
              : 'OUR HUB IS OFF';

          if (changeIn < 0 || end <= 0) {
            big = _seconds(t);
            sub = 'MATCH ENDS IN';
            next = active ? 'Hub stays ON to the end' : 'Hub stays OFF';
          } else {
            big = _seconds(changeIn);
            sub = active ? 'UNTIL HUB OFF' : 'UNTIL HUB ON';
            int nextLast = _stretchLast(tl, last + 1);
            double nextEnd = _segEnd(nextLast);
            String nextState = tl[last + 1] ? 'ON' : 'OFF';
            next = nextEnd <= 0
                ? 'Then $nextState to the end (${end.round()}s)'
                : 'Then $nextState for ${(end - nextEnd).round()}s';
          }
        }

        Color textColor = color == GForceColors.inactive
            ? Colors.grey
            : Colors.white;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 24,
              child: _fit(_Pill(title, color, icon: Icons.sports_basketball)),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _Pulse(
                active: warning,
                child: LayoutBuilder(
                  builder: (context, box) {
                    double size = math.min(box.maxWidth, box.maxHeight);
                    return Center(
                      child: SizedBox.square(
                        dimension: size,
                        child: CustomPaint(
                          painter: _RingPainter(
                            progress: progress.clamp(0.0, 1.0),
                            color: color,
                          ),
                          child: Padding(
                            padding: EdgeInsets.all(size * 0.18),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: _fit(
                                    Text(
                                      big,
                                      style: TextStyle(
                                        fontSize: 80,
                                        height: 1.0,
                                        fontWeight: FontWeight.w900,
                                        color: textColor,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: _fit(
                                    Text(
                                      sub,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: color == GForceColors.inactive
                                            ? Colors.grey
                                            : color,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 18,
              child: _fit(
                Text(
                  next,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        );
      });
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;

  _RingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    double stroke = size.shortestSide * 0.09;
    Rect rect = (Offset.zero & size).deflate(stroke / 2 + 2);
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = Colors.white10
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (progress <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

// ============================================================================
// 7. GAME INFO – season, match schedule, auto result, what to do now, rules
// ============================================================================

class GForceGameInfoModel extends GForceModel {
  @override
  String get type => GForceGameInfo.widgetType;

  @override
  List<String> get keys => const [
    'Match/Time',
    'Match/PhaseIndex',
    'Match/Timeline',
    'Match/Alliance',
    'Match/FirstInactive',
    'Match/WonAuto',
    'Hub/Active',
    'Robot/Mode',
    'Robot/FMSAttached',
    'Robot/MatchNumber',
  ];

  GForceGameInfoModel({
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.period,
  });

  GForceGameInfoModel.fromJson({
    required super.ntConnection,
    required super.preferences,
    required super.jsonData,
  }) : super.fromJson();
}

class GForceGameInfo extends NTWidget {
  static const String widgetType = 'G-Force Game Info';

  const GForceGameInfo({super.key});

  /// What to do now in a hub-shift season. [idx] is the robot's phase index.
  static String _hubAdvice(int idx, bool known, bool active, bool wonAuto) {
    switch (idx) {
      case 0:
        return "Both hubs ON. Score as much as you can – the AUTO winner's hub is OFF first.";
      case 1:
        if (!known) return 'Both hubs ON. Waiting for FMS shift order…';
        return wonAuto
            ? 'Both hubs ON. We won AUTO → our hub is OFF in Shift 1.'
            : 'Both hubs ON. We lost AUTO → our hub is ON in Shift 1.';
      case 2:
      case 3:
      case 4:
      case 5:
        if (!known) return 'Shift order unknown – shoot anyway.';
        return active
            ? 'Our hub is ON – shoot fuel!'
            : 'Our hub is OFF – collect fuel, defend, get in range.';
      case 6:
        return 'Both hubs ON – score and climb!';
      default:
        return 'Robot disabled. Match info shows here when the match starts.';
    }
  }

  @override
  Widget build(BuildContext context) => _gforceBuilder<GForceGameInfoModel>(
    context,
    (context, m) {
      Season season = Seasons.current.value;
      double time = m.d('Match/Time', -1);
      String alliance = m.s('Match/Alliance', '?');
      String firstInactive = m.s('Match/FirstInactive', '?');
      bool known = firstInactive != '?' && alliance != '?';
      bool wonAuto = m.b('Match/WonAuto');
      int matchNumber = m.d('Robot/MatchNumber').round();
      List<bool> timeline = _timelineOf(m);
      _MatchNow now = _MatchNow.of(season, m.s('Robot/Mode'), time);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 24,
            child: _fit(
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  _Pill(season.label, GForceColors.teal, icon: Icons.stadium),
                  _Pill(
                    alliance == '?'
                        ? 'NO ALLIANCE'
                        : '${alliance.toUpperCase()} ALLIANCE',
                    GForceColors.alliance(alliance),
                    icon: Icons.shield,
                  ),
                  if (season.hubShifts) ...[
                    _Pill(
                      firstInactive == '?'
                          ? 'NO GAME DATA'
                          : 'GAME DATA: ${firstInactive[0]}',
                      firstInactive == '?'
                          ? Colors.grey
                          : GForceColors.alliance(firstInactive),
                      icon: Icons.sensors,
                    ),
                    _Pill(
                      !known
                          ? 'AUTO RESULT ?'
                          : wonAuto
                          ? 'WE WON AUTO'
                          : 'WE LOST AUTO',
                      !known
                          ? Colors.grey
                          : wonAuto
                          ? GForceColors.gold
                          : GForceColors.teal,
                      icon: Icons.emoji_events,
                    ),
                  ],
                  if (m.b('Robot/FMSAttached') && matchNumber > 0)
                    _Pill('MATCH $matchNumber', GForceColors.lime),
                ],
              ),
              alignment: Alignment.centerLeft,
            ),
          ),
          const SizedBox(height: 6),
          if (season.phases.isEmpty)
            Expanded(child: _PendingSeason(season: season))
          else ...[
            if (season.hubShifts) ...[
              SizedBox(
                height: 20,
                child: _fit(
                  Text(
                    _hubAdvice(
                      m.d('Match/PhaseIndex', 7).round(),
                      known,
                      m.b('Hub/Active'),
                      wonAuto,
                    ),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  alignment: Alignment.centerLeft,
                ),
              ),
              const SizedBox(height: 6),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (int i, SeasonPhase phase)
                      in season.phases.indexed)
                    Expanded(
                      child: _scheduleRow(season, phase, i, now, known, [
                        ...timeline,
                      ]),
                    ),
                ],
              ),
            ),
          ],
          if (season.rules.isNotEmpty) ...[
            const SizedBox(height: 4),
            SizedBox(
              height: 15.0 * season.rules.length,
              child: _fit(
                Text(
                  season.rules.map((rule) => '• $rule').join('\n'),
                  style: const TextStyle(fontSize: 11, color: Colors.white60),
                ),
                alignment: Alignment.centerLeft,
              ),
            ),
          ],
        ],
      );
    },
  );

  static Widget _scheduleRow(
    Season season,
    SeasonPhase phase,
    int index,
    _MatchNow now,
    bool known,
    List<bool> timeline,
  ) {
    String status = '';
    Color statusColor = Colors.grey;
    if (season.hubShifts) {
      if (phase.both) {
        status = 'BOTH ON';
        statusColor = GForceColors.teal;
      } else if (!known || index >= timeline.length) {
        status = '?';
      } else {
        status = timeline[index] ? 'OUR HUB ON' : 'OUR HUB OFF';
        statusColor = timeline[index] ? GForceColors.active : GForceColors.bad;
      }
    }
    int currentIndex = now.phase == null
        ? -1
        : season.phases.indexOf(now.phase!);
    return _ScheduleRow(
      name: phase.name,
      range: phase.range,
      status: status,
      statusColor: statusColor,
      current: index == currentIndex,
      past: index < currentIndex,
      timeLeft: index == currentIndex ? now.phaseLeft : null,
    );
  }
}

/// The part of the match we are in, worked out from the season's schedule.
class _MatchNow {
  final bool running;
  final bool auto;
  final double time;
  final SeasonPhase? phase;

  const _MatchNow._(this.running, this.auto, this.time, this.phase);

  factory _MatchNow.of(Season season, String mode, double time) {
    bool auto = mode == 'Auto';
    bool running = time >= 0 && (auto || mode == 'Teleop');
    return _MatchNow._(
      running,
      auto,
      time,
      running ? season.phaseAt(auto ? 'auto' : 'teleop', time) : null,
    );
  }

  String get name =>
      phase?.name ??
      (!running
          ? 'WAITING FOR MATCH'
          : auto
          ? 'AUTO'
          : 'TELEOP');

  double get phaseLeft => phase == null ? time : time - phase!.end;
}

/// Shown until the season's game is known.
class _PendingSeason extends StatefulWidget {
  final Season season;

  const _PendingSeason({required this.season});

  @override
  State<_PendingSeason> createState() => _PendingSeasonState();
}

class _PendingSeasonState extends State<_PendingSeason> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _countdown {
    DateTime? kickoff = widget.season.kickoff;
    if (kickoff == null) return 'Game not announced yet';
    Duration left = kickoff.difference(DateTime.now());
    if (left.isNegative) return 'The game is out!';
    if (left.inDays > 0) {
      return 'Kickoff in ${left.inDays} days ${left.inHours % 24} h';
    }
    return 'Kickoff in ${left.inHours} h ${left.inMinutes % 60} min';
  }

  @override
  Widget build(BuildContext context) => _fit(
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.season.name,
          style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
        ),
        Text(
          _countdown,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: GForceColors.gold,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'The match schedule and rules are added after kickoff.',
          style: TextStyle(fontSize: 13, color: Colors.white60),
        ),
      ],
    ),
  );
}

class _ScheduleRow extends StatelessWidget {
  final String name;
  final String range;
  final String status;
  final Color statusColor;
  final bool current;
  final bool past;
  final double? timeLeft;

  const _ScheduleRow({
    required this.name,
    required this.range,
    required this.status,
    required this.statusColor,
    required this.current,
    required this.past,
    this.timeLeft,
  });

  static Widget _cell(double width, String text, TextStyle style) => SizedBox(
    width: width,
    child: Text(text, maxLines: 1, style: style),
  );

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: past ? 0.4 : 1,
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: 1),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: current ? GForceColors.teal.withValues(alpha: 0.35) : null,
        border: current ? Border.all(color: GForceColors.teal) : null,
        borderRadius: BorderRadius.circular(4),
      ),
      child: _fit(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 18,
              child: current
                  ? const Icon(Icons.play_arrow, size: 14)
                  : past
                  ? const Icon(Icons.check, size: 12)
                  : null,
            ),
            _cell(
              100,
              name,
              const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            _cell(
              100,
              range,
              const TextStyle(
                fontSize: 12,
                color: Colors.white70,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            _cell(
              96,
              status,
              TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: statusColor,
              ),
            ),
            _cell(
              40,
              timeLeft == null ? '' : '${timeLeft!.ceil()}s',
              const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ============================================================================
// 8. MATCH CLOCK – big clock and current phase, for any season
// ============================================================================

class GForceMatchClockModel extends GForceModel {
  @override
  String get type => GForceMatchClock.widgetType;

  @override
  List<String> get keys => const ['Match/Time', 'Robot/Mode'];

  GForceMatchClockModel({
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.period,
  });

  GForceMatchClockModel.fromJson({
    required super.ntConnection,
    required super.preferences,
    required super.jsonData,
  }) : super.fromJson();
}

class GForceMatchClock extends NTWidget {
  static const String widgetType = 'G-Force Match Clock';

  const GForceMatchClock({super.key});

  @override
  Widget build(BuildContext context) =>
      _gforceBuilder<GForceMatchClockModel>(context, (context, m) {
        Season season = Seasons.current.value;
        _MatchNow now = _MatchNow.of(
          season,
          m.s('Robot/Mode'),
          m.d('Match/Time', -1),
        );
        Color color = !now.running
            ? Colors.grey
            : now.auto
            ? GForceColors.gold
            : now.time <= 10
            ? GForceColors.bad
            : now.time <= 30
            ? GForceColors.warning
            : GForceColors.active;

        // Progress through the phase, or the whole period without a schedule
        double? length =
            now.phase?.length ??
            (now.auto ? season.autoLength : season.teleopLength);
        double progress = now.running && length != null
            ? (now.phaseLeft / length).clamp(0.0, 1.0)
            : 0.0;

        return Column(
          children: [
            SizedBox(
              height: 24,
              child: _fit(_Pill(now.name, color, icon: Icons.flag)),
            ),
            Expanded(
              child: _fit(
                Text(
                  _formatTime(now.running ? now.time : -1),
                  style: TextStyle(
                    fontSize: 120,
                    height: 1.1,
                    fontWeight: FontWeight.w900,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            if (now.phase != null)
              SizedBox(
                height: 18,
                child: _fit(
                  Text(
                    '${now.name} ends in ${now.phaseLeft.toStringAsFixed(1)} s',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                minHeight: 8,
                value: progress,
                color: color,
                backgroundColor: GForceColors.inactive,
              ),
            ),
          ],
        );
      });
}
