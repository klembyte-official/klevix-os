// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
// The snap layouts picker: six layouts drawn as small grids. Hover or arrow
// keys pick a zone, a click or Enter places the window in it, Esc or a click
// outside closes the picker. A popup window, so KWin gives it the keyboard
// and closes it on a click elsewhere. No animations (lite mode friendly).

pragma ComponentBehavior: Bound

import QtQuick
import org.kde.kwin

Window {
    id: picker

    // Emitted once the picker has closed, for whatever reason.
    signal finished()

    property var target: null

    // Zones as fractions of the screen work area: [x, y, width, height].
    readonly property var layouts: [
        [[0, 0, 1 / 2, 1], [1 / 2, 0, 1 / 2, 1]],
        [[0, 0, 2 / 3, 1], [2 / 3, 0, 1 / 3, 1]],
        [[0, 0, 1 / 3, 1], [1 / 3, 0, 2 / 3, 1]],
        [[0, 0, 1 / 3, 1], [1 / 3, 0, 1 / 3, 1], [2 / 3, 0, 1 / 3, 1]],
        [[0, 0, 1 / 2, 1 / 2], [1 / 2, 0, 1 / 2, 1 / 2], [0, 1 / 2, 1 / 2, 1 / 2], [1 / 2, 1 / 2, 1 / 2, 1 / 2]],
        [[0, 0, 1 / 2, 1], [1 / 2, 0, 1 / 2, 1 / 2], [1 / 2, 1 / 2, 1 / 2, 1 / 2]]
    ]
    readonly property int columns: 3
    // Space between placed windows and around the work area, in pixels.
    readonly property int gap: 8

    property int selectedLayout: -1
    property int selectedZone: -1

    // The accent colour comes from the colour scheme (kdeglobals AccentColor)
    // through the application palette; Qt's and Breeze's stock blues mean no
    // accent is set, so fall back to Spark Orange.
    readonly property color accent: {
        const highlight = String(systemPalette.highlight).toLowerCase();
        return (highlight === "#308cc6" || highlight === "#3daee9") ? "#ff7a2f" : systemPalette.highlight;
    }

    SystemPalette {
        id: systemPalette
        colorGroup: SystemPalette.Active
    }

    flags: Qt.Popup | Qt.FramelessWindowHint
    color: "transparent"
    visible: false
    width: panel.width
    height: panel.height

    onVisibleChanged: {
        if (!visible) {
            finished();
        }
    }

    function workArea(window) {
        // The area a maximized window gets: the window's screen minus panels.
        return Workspace.clientArea(Workspace.MaximizeArea, window.output, Workspace.currentDesktop);
    }

    // The maximise button the picker was opened from (hover), or null (Meta+Z).
    property var anchorRect: null

    function openFor(window, anchor) {
        if (!window) {
            finished();
            return;
        }
        target = window;
        anchorRect = anchor || null;
        const area = workArea(window);
        if (anchorRect) {
            // Below the button, kept inside the work area.
            const left = anchorRect.x + anchorRect.width / 2 - width / 2;
            x = Math.round(Math.max(area.x + gap, Math.min(left, area.x + area.width - width - gap)));
            y = Math.round(Math.max(area.y + gap, Math.min(anchorRect.y + anchorRect.height + 4, area.y + area.height - height - gap)));
        } else {
            x = Math.round(area.x + (area.width - width) / 2);
            y = Math.round(area.y + (area.height - height) / 2);
        }
        show();
        keys.forceActiveFocus();
        if (anchorRect) {
            leaveCheck.start();
        }
    }

    // Opened by hovering: close once the pointer has left both the button
    // (and the small gap below it) and the picker for a moment.
    Timer {
        id: leaveCheck
        interval: 250
        repeat: true
        property int misses: 0
        onTriggered: {
            const pos = Workspace.cursorPos;
            const a = picker.anchorRect;
            const nearButton = a && pos.x >= a.x - 8 && pos.x < a.x + a.width + 8 && pos.y >= a.y && pos.y < picker.y + 4;
            const overPicker = pos.x >= picker.x && pos.x < picker.x + picker.width && pos.y >= picker.y && pos.y < picker.y + picker.height;
            misses = (nearButton || overPicker) ? 0 : misses + 1;
            if (misses >= 3) {
                stop();
                picker.close();
            }
        }
    }

    function zoneGeometry(zone, area) {
        const edge = 0.001;
        let left = area.x + zone[0] * area.width;
        let top = area.y + zone[1] * area.height;
        let right = area.x + (zone[0] + zone[2]) * area.width;
        let bottom = area.y + (zone[1] + zone[3]) * area.height;
        // A full gap at the work area edges, half a gap on each side between zones.
        left += zone[0] < edge ? gap : gap / 2;
        top += zone[1] < edge ? gap : gap / 2;
        right -= zone[0] + zone[2] > 1 - edge ? gap : gap / 2;
        bottom -= zone[1] + zone[3] > 1 - edge ? gap : gap / 2;
        return Qt.rect(Math.round(left), Math.round(top), Math.round(right - left), Math.round(bottom - top));
    }

    function apply(layoutIndex, zoneIndex) {
        const window = target;
        if (!window || layoutIndex < 0 || zoneIndex < 0) {
            close();
            return;
        }
        const geometry = zoneGeometry(layouts[layoutIndex][zoneIndex], workArea(window));
        close();
        if (window.fullScreen) {
            window.fullScreen = false;
        }
        if (window.maximizeMode !== 0) {
            window.setMaximize(false, false);
        }
        if (window.tile) {
            window.tile = null;
        }
        window.frameGeometry = geometry;
    }

    function select(layoutIndex, zoneIndex) {
        selectedLayout = layoutIndex;
        selectedZone = zoneIndex;
    }

    // Left/Right walk through every zone in reading order; Up/Down jump to
    // the layout above or below.
    function step(delta) {
        if (selectedLayout < 0) {
            select(0, 0);
            return;
        }
        let layoutIndex = selectedLayout;
        let zoneIndex = selectedZone + delta;
        if (zoneIndex >= layouts[layoutIndex].length) {
            layoutIndex = (layoutIndex + 1) % layouts.length;
            zoneIndex = 0;
        } else if (zoneIndex < 0) {
            layoutIndex = (layoutIndex + layouts.length - 1) % layouts.length;
            zoneIndex = layouts[layoutIndex].length - 1;
        }
        select(layoutIndex, zoneIndex);
    }

    function stepRow(delta) {
        if (selectedLayout < 0) {
            select(0, 0);
            return;
        }
        const layoutIndex = (selectedLayout + delta * columns + layouts.length) % layouts.length;
        select(layoutIndex, Math.min(selectedZone, layouts[layoutIndex].length - 1));
    }

    // Close with the window being placed.
    Connections {
        target: picker.target
        ignoreUnknownSignals: true
        function onClosed() {
            picker.close();
        }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Escape:
                picker.close();
                break;
            case Qt.Key_Z:
                if (event.modifiers & Qt.MetaModifier) {
                    picker.close();
                }
                break;
            case Qt.Key_Right:
            case Qt.Key_Tab:
                picker.step(1);
                break;
            case Qt.Key_Left:
            case Qt.Key_Backtab:
                picker.step(-1);
                break;
            case Qt.Key_Down:
                picker.stepRow(1);
                break;
            case Qt.Key_Up:
                picker.stepRow(-1);
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
            case Qt.Key_Space:
                if (picker.selectedLayout < 0) {
                    picker.select(0, 0);
                } else {
                    picker.apply(picker.selectedLayout, picker.selectedZone);
                }
                break;
            default:
                return;
            }
            event.accepted = true;
        }
    }

    Rectangle {
        id: panel
        width: content.implicitWidth + 2 * 14
        height: content.implicitHeight + 2 * 14
        radius: 14
        // Klevix surface #151B2B at 92 %.
        color: Qt.rgba(0x15 / 255, 0x1b / 255, 0x2b / 255, 0.92)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        Column {
            id: content
            x: 14
            y: 14
            spacing: 10

            Text {
                text: "Snap layouts"
                color: "#c9ced8"
                font.family: "Inter"
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Grid {
                columns: picker.columns
                spacing: 8

                Repeater {
                    model: picker.layouts

                    delegate: Rectangle {
                        id: layoutTile

                        required property int index
                        required property var modelData

                        width: 116
                        height: 72
                        radius: 8
                        color: picker.selectedLayout === index ? Qt.rgba(1, 1, 1, 0.06) : "transparent"

                        Item {
                            id: zones
                            anchors.fill: parent
                            anchors.margins: 6

                            readonly property real innerGap: 4

                            Repeater {
                                model: layoutTile.modelData

                                delegate: Rectangle {
                                    id: zoneRect

                                    required property int index
                                    required property var modelData

                                    readonly property bool selected: picker.selectedLayout === layoutTile.index && picker.selectedZone === index
                                    readonly property real leftInset: modelData[0] > 0.001 ? zones.innerGap / 2 : 0
                                    readonly property real topInset: modelData[1] > 0.001 ? zones.innerGap / 2 : 0
                                    readonly property real rightInset: modelData[0] + modelData[2] < 0.999 ? zones.innerGap / 2 : 0
                                    readonly property real bottomInset: modelData[1] + modelData[3] < 0.999 ? zones.innerGap / 2 : 0

                                    x: modelData[0] * zones.width + leftInset
                                    y: modelData[1] * zones.height + topInset
                                    width: modelData[2] * zones.width - leftInset - rightInset
                                    height: modelData[3] * zones.height - topInset - bottomInset
                                    radius: 4
                                    color: selected ? picker.accent : "#222b42"

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: picker.select(layoutTile.index, zoneRect.index)
                                        onClicked: picker.apply(layoutTile.index, zoneRect.index)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
