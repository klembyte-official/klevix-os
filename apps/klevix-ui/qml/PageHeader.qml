// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

RowLayout {
    id: header

    property string title: ""
    property string subtitle: ""
    default property alias actions: actionRow.data

    spacing: 16

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Text {
            text: header.title
            color: Theme.text
            font.family: Theme.display
            font.pixelSize: Theme.hero
            font.weight: Font.DemiBold
            Layout.fillWidth: true
            elide: Text.ElideRight
            Accessible.role: Accessible.Heading
        }
        Text {
            visible: header.subtitle.length > 0
            text: header.subtitle
            color: Theme.textMuted
            font.pixelSize: Theme.textLarge
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }

    RowLayout {
        id: actionRow
        spacing: 8
        Layout.alignment: Qt.AlignBottom
    }
}
