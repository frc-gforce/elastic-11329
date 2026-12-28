import 'package:elastic_dashboard/gforce/season.dart';
import 'package:elastic_dashboard/services/nt_connection.dart';

/// Where (0, 0) is in the robot's field coordinates.
enum FieldOrigin {
  /// Detected from the robot, otherwise the season's origin.
  auto('auto', 'Automatic'),

  /// Blue alliance corner, +X towards red.
  blueWall('blue_wall', 'Blue corner (WPILib 2026)'),

  /// Center of the field, +X towards blue.
  center('center', 'Field center (WPILib 2027+)'),

  /// The robot's own alliance corner: the image turns with the alliance.
  alliance('alliance', 'Own alliance corner (Orbit)');

  final String key;
  final String displayName;

  const FieldOrigin(this.key, this.displayName);

  @override
  String toString() => displayName;

  static FieldOrigin fromKey(String? key) => values.firstWhere(
    (origin) => origin.key == key,
    orElse: () => FieldOrigin.auto,
  );

  /// WPILib 2027 renamed the `FMSInfo` table to `DriverStation`, which tells
  /// the two coordinate systems apart whatever season is selected.
  FieldOrigin resolve(NTConnection ntConnection) {
    if (this != auto) return this;
    if (ntConnection.getTopicFromName('/DriverStation/ControlWord') != null) {
      return center;
    }
    if (ntConnection.getTopicFromName('/FMSInfo/FMSControlData') != null) {
      return blueWall;
    }
    final FieldOrigin season = fromKey(Seasons.current.value.fieldOrigin);
    return season == auto ? blueWall : season;
  }
}
