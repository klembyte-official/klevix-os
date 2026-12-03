// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// One short line with a small accent dot in front.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

RowLayout {
    id: bullet

    property string text: ""

    spacing: 9
    Layout.fillWidth: true

    Rectangle {
        width: 5
        height: 5
        radius: 2.5
        color: Theme.accent
        Layout.alignment: Qt.AlignTop
        Layout.topMargin: 6
    }
    Text {
        text: bullet.text
        color: Theme.text
        font.pixelSize: Theme.textBody
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }
}
