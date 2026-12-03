// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A Klevix app window: Night background with the desktop blur behind it
// (opaque in lite mode), Inter, and the Klevix palette for every control.

import QtQuick
import QtQuick.Controls.Basic
import org.klevix.ui

ApplicationWindow {
    id: window

    // Pages, for --page and for the build's screenshots: set by each app.
    property var pageKeys: []
    property string currentPage: ""

    width: 1180
    height: 760
    minimumWidth: 760
    minimumHeight: 520
    visible: true
    color: Theme.lite ? Theme.background : Theme.wash(Theme.background, Theme.dark ? 0.88 : 0.92)
    font.family: Theme.font
    font.pixelSize: Theme.textBody

    palette.window: Theme.background
    palette.windowText: Theme.text
    palette.base: Theme.surface
    palette.text: Theme.text
    palette.button: Theme.surfaceRaised
    palette.buttonText: Theme.text
    palette.highlight: Theme.accent
    palette.highlightedText: Theme.onAccent
    palette.placeholderText: Theme.textFaint
    palette.mid: Theme.line

    Component.onCompleted: Desktop.blurBehind(window, true)
    Connections {
        target: Desktop
        function onThemeChanged() { Desktop.blurBehind(window, true) }
    }

    // A soft accent glow along the top, behind everything.
    Rectangle {
        anchors.fill: parent
        z: -1
        visible: !Theme.lite
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.wash(Theme.accent, Theme.dark ? 0.08 : 0.05) }
            GradientStop { position: 0.4; color: "transparent" }
        }
    }
}
