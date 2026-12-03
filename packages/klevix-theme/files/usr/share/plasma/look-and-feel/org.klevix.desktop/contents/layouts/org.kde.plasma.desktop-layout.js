// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
// The Klevix desktop at first login: the Klevix wallpaper, one floating
// taskbar along the bottom with the start button and apps in the middle.

const wallpaper = "file:///usr/share/wallpapers/Klevix/";

desktopsForActivity(currentActivity()).forEach(function (desktop) {
    desktop.wallpaperPlugin = "org.kde.image";
    desktop.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desktop.writeConfig("Image", wallpaper);
    desktop.writeConfig("FillMode", "2");
});

const panel = new Panel;
panel.location = "bottom";
panel.height = 2 * Math.ceil(gridUnit * 2.6 / 2);
panel.floating = true;
panel.hiding = "none";

panel.addWidget("org.kde.plasma.panelspacer");

const start = panel.addWidget("org.klevix.startmenu");
start.currentConfigGroup = ["Shortcuts"];
start.writeConfig("global", "Alt+F1");

panel.addWidget("org.klevix.taskview");

const tasks = panel.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "applications:org.kde.dolphin.desktop",
    "applications:org.wezfurlong.wezterm.desktop",
    "applications:systemsettings.desktop"
]);
tasks.writeConfig("groupingStrategy", "1");
tasks.writeConfig("showToolTips", "true");
tasks.writeConfig("highlightWindows", "true");
tasks.writeConfig("indicateAudioStreams", "true");
tasks.writeConfig("iconSpacing", "2");

panel.addWidget("org.kde.plasma.panelspacer");

const tray = panel.addWidget("org.kde.plasma.systemtray");
const clock = panel.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("showDate", "true");
clock.writeConfig("dateFormat", "shortDate");
clock.writeConfig("showSeconds", "Never");
clock.writeConfig("use24hFormat", "2");

panel.addWidget("org.klevix.quicksettings");
panel.addWidget("org.kde.plasma.showdesktop");
