// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Slim segmented progress for the wizard: one segment per step, the current
// one longer, with the step name underneath.

import QtQuick
import org.klevix.ui

Column {
    id: progress

    property int count: 5
    property int current: 0 // 0-based
    property string label: ""

    spacing: 8
    Accessible.role: Accessible.ProgressBar
    Accessible.name: "Step " + (current + 1) + " of " + count + ": " + label

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 6
        Repeater {
            model: progress.count
            delegate: Rectangle {
                required property int index
                width: index === progress.current ? 40 : 20
                height: 4
                radius: 2
                color: index <= progress.current ? Theme.accent : Theme.lineStrong
                Behavior on width { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.slow } }
            }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: progress.label
        color: Theme.textMuted
        font.pixelSize: Theme.textSmall
        font.weight: Font.DemiBold
        font.letterSpacing: 1.2
        font.capitalization: Font.AllUppercase
    }
}
