# ![G-Force 11329](assets/gforce/logo_full.png)

# G-Force Elastic

The driver dashboard of FRC Team **11329 G-Force**, ready for **BIOCORE 2027**.

> **Forked from [Team1690/orbit-elastic-dashboard](https://github.com/Team1690/orbit-elastic-dashboard)** by FRC Team 1690 Orbit,
> which is a fork of [Elastic](https://github.com/Gold872/elastic_dashboard) by Nadav from FRC Team 353, the POBots.
> Thank you both!

## What G-Force adds

- **Season selector** in the menu bar: `2027 BIOCORE` or `2026 REBUILT`. Every season has its own field, match schedule,
  rules and layout, and remembers your changes to that layout.
- **Team widgets** (*Add Widget → G-Force*, they can be placed without a robot):

  | Widget | Shows |
  |---|---|
  | Header | Logo, alliance, mode, battery, CAN usage, speed, vision tags, FMS |
  | Match Clock | Big match timer and the current part of the match, for any season |
  | Game Info | The season's schedule and rules, auto result, what to do now |
  | Motors | Every motor: connected, output, RPM, current, temperature |
  | Checklist | Pre-match checks |
  | Hub Timer, Shift Clock, Shooter | REBUILT only: hub shifts, distance and aim |

- **Clear errors**: `NO ROBOT` when there is no connection, `NO DATA` when the robot is connected but its code doesn't run
  `GForceDashboard`.
- **Ready for the 2027 control system**, next to the roboRIO one: the new FIRST Driver Station, Systemcore addresses,
  WPILib 2027 choosers (`Selectable`) and field coordinates measured from the field center. The app detects which one the
  robot uses.

Everything Orbit added is still here: match recording, CSV logs, keyboard shortcuts and extra field markers. Recording and
logs start only when the robot publishes Orbit's `/Match/Enabled`, `/Match/FMSConnected` and `/Log/...` topics.

> **BIOCORE is not out yet.** The game is revealed on January 9, 2027. Until then the 2027 season has a placeholder field and
> no match schedule. See [docs/SEASONS.md](docs/SEASONS.md) for what to fill in after kickoff.

## Install

1. Download **`GForce-Elastic-Setup.exe`** from [Releases](https://github.com/frc-gforce/elastic-11329/releases/latest) and double-click it.
   Windows may warn because the file is not signed: *More info → Run anyway*. No administrator needed.
2. Leave *Open it from the Driver Station* on. It replaces the Elastic that WPILib installed and keeps a copy in
   `elastic.original`. Removing G-Force Elastic in the Windows settings puts that one back.
3. In the Driver Station choose **Dashboard Type → Elastic**.

## Robot code

The team widgets read the `/GForce` table that `frc.robot.dashboard.GForceDashboard` publishes in the robot project
([Biocore2027](https://github.com/frc-gforce/Biocore2027)).

## Build

Needs Flutter **3.44.3** and, on Windows, Visual Studio with *Desktop development with C++*.

```powershell
flutter pub get
flutter build windows --release
powershell -ExecutionPolicy Bypass -File tools\make-package.ps1
```

The package is written to `dist\GForce-Elastic.zip`. To run the tests:

```powershell
dart run build_runner build
flutter test
```

## Getting updates from Orbit

```powershell
git fetch https://github.com/Team1690/orbit-elastic-dashboard.git main
git merge FETCH_HEAD
```

Our code is in `lib/gforce/` to keep these merges small.
