"""Generates the built-in layout of every season: assets/seasons/<year>-layout.json.

Run from the repository root: python tools/make_layout.py
After changing a layout, bump "layout_version" in assets/seasons/<year>.json.
"""
import json

G = 128.0
TEAL = 0xFF5A9A92
ORANGE = 0xFFD9531E


def w(type_, title, x, y, width, height, **props):
    return {
        "title": title,
        "x": x * G, "y": y * G, "width": width * G, "height": height * G,
        "type": type_,
        "showTitle": type_ != "G-Force Header",
        "properties": {"period": 0.06, **props},
    }


def gforce(kind, title, x, y, width, height):
    return w("G-Force " + kind, title, x, y, width, height, topic="/GForce")


def field(game, x, y, width, height):
    return w("Field", "Field", x, y, width, height,
             topic="/SmartDashboard/GForce Field", field_game=game, field_origin="auto",
             robot_width=0.85, robot_length=0.85, show_other_objects=True,
             show_trajectories=True, field_rotation=0.0,
             robot_color=ORANGE, trajectory_color=TEAL,
             show_robot_outside_widget=True)


def chooser(title, topic, x, y, width, height=1):
    return w("ComboBox Chooser", title, x, y, width, height, topic=topic, sort_options=False)


def graph(title, topic, x, y, width, height, lo=None, hi=None, color=TEAL):
    props = dict(topic=topic, period=0.033, data_type="double", time_displayed=10.0,
                 color=color, line_width=2.0)
    if lo is not None:
        props["min_value"] = lo
    if hi is not None:
        props["max_value"] = hi
    return w("Graph", title, x, y, width, height, **props)


swerve = lambda x, y, wd, h: w("YAGSL Swerve Drive", "Swerve", x, y, wd, h,
                                topic="/SmartDashboard/swerve", show_robot_rotation=True,
                                show_desired_states=True, angle_offset=0.0)

match_time = lambda x, y, wd, h: w("Match Time", "Match Time", x, y, wd, h,
                                    topic="/GForce/Match/Time", data_type="double",
                                    time_display_mode="Minutes and Seconds",
                                    red_start_time=15, yellow_start_time=30)

rebuilt = [
    {"name": "Match", "containers": [
        gforce("Header", "G-Force 11329", 0, 0, 10, 1),
        chooser("Auto", "/SmartDashboard/Auto", 10, 0, 5),
        gforce("Hub Timer", "Hub Timer", 0, 1, 4, 3),
        gforce("Shift Clock", "Hub Shift", 0, 4, 4, 2),
        field("Rebuilt", 4, 1, 6, 5),
        gforce("Game Info", "Game Info", 10, 1, 5, 3),
        gforce("Shooter", "Shooter", 10, 4, 3, 2),
        match_time(13, 4, 2, 2),
    ]},
    {"name": "Pre-Match", "containers": [
        gforce("Header", "G-Force 11329", 0, 0, 10, 1),
        chooser("Auto", "/SmartDashboard/Auto", 10, 0, 3),
        chooser("Shift Override (practice)", "/SmartDashboard/Shift Override", 13, 0, 2),
        gforce("Checklist", "Pre-Match Checklist", 0, 1, 3, 4),
        match_time(0, 5, 3, 1),
        field("Rebuilt", 3, 1, 9, 5),
        w("Voltage View", "Battery", 12, 1, 3, 1, topic="/GForce/Robot/Battery",
          data_type="double", min_value=10.0, max_value=13.5, divisions=5,
          inverted=False, orientation="horizontal"),
        graph("Battery", "/GForce/Robot/Battery", 12, 2, 3, 2, 9, 13.5),
        w("FMSInfo", "FMS", 12, 4, 3, 1, topic="/FMSInfo"),
        w("Boolean Box", "On Auto Start Pose", 12, 5, 3, 1, topic="/GForce/Auto/AtStart",
          data_type="boolean", true_color=0xFF2ECC71, false_color=0xFFE53935,
          true_icon="None", false_icon="None"),
    ]},
    {"name": "Pit", "containers": [
        gforce("Header", "G-Force 11329", 0, 0, 10, 1),
        chooser("Auto", "/SmartDashboard/Auto", 10, 0, 5),
        gforce("Motors", "Motors", 0, 1, 6, 5),
        swerve(6, 1, 3, 3),
        gforce("Shooter", "Shooter", 6, 4, 3, 2),
        graph("Battery", "/GForce/Robot/Battery", 9, 1, 3, 2, 9, 13.5),
        graph("Shooter RPM", "/GForce/Shooter/ActualRPM", 12, 1, 3, 2, 0, 6000, ORANGE),
        graph("CAN Utilization %", "/GForce/Robot/CANUtilization", 9, 3, 3, 3, 0, 100, ORANGE),
        gforce("Checklist", "Checklist", 12, 3, 3, 3),
    ]},
]

biocore = [
    {"name": "Match", "containers": [
        gforce("Header", "G-Force 11329", 0, 0, 10, 1),
        chooser("Auto", "/SmartDashboard/Auto", 10, 0, 5),
        gforce("Match Clock", "Match Clock", 0, 1, 4, 3),
        swerve(0, 4, 4, 2),
        field("Biocore", 4, 1, 6, 5),
        gforce("Game Info", "Game Info", 10, 1, 5, 3),
        gforce("Motors", "Motors", 10, 4, 5, 2),
    ]},
    {"name": "Pre-Match", "containers": [
        gforce("Header", "G-Force 11329", 0, 0, 10, 1),
        chooser("Auto", "/SmartDashboard/Auto", 10, 0, 5),
        gforce("Checklist", "Pre-Match Checklist", 0, 1, 3, 5),
        field("Biocore", 3, 1, 9, 5),
        w("Voltage View", "Battery", 12, 1, 3, 1, topic="/GForce/Robot/Battery",
          data_type="double", min_value=10.0, max_value=13.5, divisions=5,
          inverted=False, orientation="horizontal"),
        graph("Battery", "/GForce/Robot/Battery", 12, 2, 3, 2, 9, 13.5),
        w("Boolean Box", "On Auto Start Pose", 12, 4, 3, 1, topic="/GForce/Auto/AtStart",
          data_type="boolean", true_color=0xFF2ECC71, false_color=0xFFE53935,
          true_icon="None", false_icon="None"),
        gforce("Match Clock", "Match Clock", 12, 5, 3, 1),
    ]},
    {"name": "Pit", "containers": [
        gforce("Header", "G-Force 11329", 0, 0, 10, 1),
        chooser("Auto", "/SmartDashboard/Auto", 10, 0, 5),
        gforce("Motors", "Motors", 0, 1, 6, 5),
        swerve(6, 1, 3, 3),
        gforce("Match Clock", "Match Clock", 6, 4, 3, 2),
        graph("Battery", "/GForce/Robot/Battery", 9, 1, 6, 2, 9, 13.5),
        graph("CAN Utilization %", "/GForce/Robot/CANUtilization", 9, 3, 3, 3, 0, 100, ORANGE),
        gforce("Checklist", "Checklist", 12, 3, 3, 3),
    ]},
]

for year, tabs in {2026: rebuilt, 2027: biocore}.items():
    layout = {
        "version": 1.0,
        "grid_size": 128,
        "tabs": [{"name": t["name"], "grid_layout": {"layouts": [], "containers": t["containers"]}} for t in tabs],
    }
    path = f"assets/seasons/{year}-layout.json"
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(layout, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print("wrote", path)
