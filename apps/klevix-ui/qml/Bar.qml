// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A thin progress or usage bar; value from 0 to 1, or indeterminate.

import QtQuick
import org.klevix.ui

Rectangle {
    id: bar

    property real value: 0
    property bool indeterminate: false
    property color tone: value > 0.9 ? Theme.bad : value > 0.75 ? Theme.warning : Theme.accent

    implicitWidth: 200
    implicitHeight: 6
    radius: height / 2
    color: Theme.surfaceRaised
    clip: true
    Accessible.role: Accessible.ProgressBar

    Rectangle {
        visible: !bar.indeterminate
        width: Math.max(bar.height, parent.width * Math.max(0, Math.min(1, bar.value)))
        height: parent.height
        radius: parent.radius
        color: bar.tone
        opacity: bar.value > 0 ? 1 : 0
        Behavior on width { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
    }

    Rectangle {
        id: runner
        visible: bar.indeterminate
        width: parent.width * 0.3
        height: parent.height
        radius: parent.radius
        color: bar.tone
        NumberAnimation on x {
            running: bar.indeterminate && bar.visible
            loops: Animation.Infinite
            from: -runner.width
            to: bar.width
            duration: 1200
            easing.type: Easing.InOutQuad
        }
    }
}
