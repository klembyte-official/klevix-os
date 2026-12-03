// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A keyboard key, drawn as a small raised cap.

import QtQuick
import org.klevix.ui

Rectangle {
    id: cap

    property string text: ""

    implicitWidth: Math.max(26, label.implicitWidth + 16)
    implicitHeight: 26
    radius: 7
    color: Theme.surfaceRaised
    border.width: 1
    border.color: Theme.lineStrong
    Accessible.ignored: true

    // The cap's lower lip.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 1
        height: 3
        radius: 6
        color: Theme.wash(Theme.dark ? "#000000" : Theme.night, Theme.dark ? 0.25 : 0.06)
    }

    Text {
        id: label
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -1
        text: cap.text
        color: Theme.text
        font.pixelSize: Theme.textSmall + 1
        font.weight: Font.DemiBold
    }
}
