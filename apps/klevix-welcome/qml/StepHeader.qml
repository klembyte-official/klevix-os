// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The title and one-line explanation at the top of a step.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

ColumnLayout {
    id: header

    property string title: ""
    property string subtitle: ""

    spacing: 6
    Layout.fillWidth: true

    Text {
        text: header.title
        color: Theme.text
        font.family: Theme.display
        font.pixelSize: 30
        font.weight: Font.DemiBold
        font.letterSpacing: -0.3
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
        Accessible.role: Accessible.Heading
        Accessible.name: text
    }
    Text {
        visible: header.subtitle.length > 0
        text: header.subtitle
        color: Theme.textMuted
        font.pixelSize: Theme.textLarge
        lineHeight: 1.15
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }
}
