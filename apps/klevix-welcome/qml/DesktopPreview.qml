// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A miniature Klevix desktop in dark or light, in the chosen accent: a
// wallpaper glow, one window and the centred taskbar.

import QtQuick
import org.klevix.ui

Rectangle {
    id: preview

    property bool dark: true
    property color accent: Theme.accent

    readonly property color base: dark ? "#0B0F1A" : "#E9EDF5"
    readonly property color panel: dark ? "#151B2B" : "#FFFFFF"
    readonly property color raised: dark ? "#222B42" : "#EEF1F7"
    readonly property color ink: dark ? "#F5F7FB" : "#0B0F1A"
    readonly property color faint: dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.04, 0.06, 0.1, 0.12)
    readonly property color edge: dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.04, 0.06, 0.1, 0.08)

    implicitWidth: 320
    implicitHeight: 190
    radius: 10
    color: base
    clip: true
    Accessible.ignored: true

    // Wallpaper: a soft accent glow from the lower right.
    Glow {
        width: parent.width * 1.2
        height: width
        x: parent.width * 0.3
        y: parent.height * 0.05
        color: preview.accent
        strength: preview.dark ? 0.42 : 0.34
    }
    Glow {
        width: parent.width
        height: width
        x: -parent.width * 0.45
        y: -parent.height * 0.95
        color: preview.dark ? "#5A73D9" : "#5A80FF"
        strength: preview.dark ? 0.22 : 0.18
    }

    // A window.
    Rectangle {
        id: win
        z: 1
        x: parent.width * 0.11
        y: parent.height * 0.12
        width: parent.width * 0.62
        height: parent.height * 0.62
        radius: 7
        color: preview.panel
        border.width: 1
        border.color: preview.edge

        Row {
            x: 8
            y: 7
            spacing: 4
            Repeater {
                model: 3
                delegate: Rectangle { width: 5; height: 5; radius: 2.5; color: preview.faint }
            }
        }
        // Sidebar
        Rectangle {
            x: 6
            y: 19
            width: win.width * 0.26
            height: win.height - 25
            radius: 4
            color: preview.raised
            Column {
                x: 6
                y: 7
                spacing: 6
                Rectangle { width: 30; height: 4; radius: 2; color: preview.accent }
                Rectangle { width: 22; height: 4; radius: 2; color: preview.faint }
                Rectangle { width: 26; height: 4; radius: 2; color: preview.faint }
                Rectangle { width: 18; height: 4; radius: 2; color: preview.faint }
            }
        }
        // Content
        Column {
            x: win.width * 0.26 + 16
            y: 22
            spacing: 6
            Rectangle { width: win.width * 0.42; height: 6; radius: 3; color: preview.ink; opacity: 0.85 }
            Rectangle { width: win.width * 0.55; height: 4; radius: 2; color: preview.faint }
            Rectangle { width: win.width * 0.48; height: 4; radius: 2; color: preview.faint }
            Item { width: 1; height: 4 }
            Row {
                spacing: 5
                Rectangle { width: 34; height: 12; radius: 4; color: preview.accent }
                Rectangle { width: 26; height: 12; radius: 4; color: preview.raised }
            }
        }
    }

    // A second, smaller window behind on the right.
    Rectangle {
        x: parent.width * 0.68
        y: parent.height * 0.2

        width: parent.width * 0.24
        height: parent.height * 0.42
        radius: 6
        color: preview.panel
        opacity: 0.85
        border.width: 1
        border.color: preview.edge
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.5
            height: width
            radius: width / 2
            color: "transparent"
            border.width: 3
            border.color: preview.accent
        }
    }

    // The taskbar.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 7
        width: bar.implicitWidth + 14
        height: 18
        radius: 6
        color: preview.dark ? Qt.rgba(0.08, 0.1, 0.17, 0.92) : Qt.rgba(1, 1, 1, 0.92)
        border.width: 1
        border.color: preview.edge
        Row {
            id: bar
            anchors.centerIn: parent
            spacing: 5
            Rectangle { width: 10; height: 10; radius: 3; color: preview.accent }
            Repeater {
                model: 4
                delegate: Rectangle { width: 10; height: 10; radius: 3; color: preview.faint }
            }
        }
    }
}
