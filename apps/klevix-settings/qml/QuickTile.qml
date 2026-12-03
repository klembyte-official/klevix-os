// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A tile on the System page that opens another page.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Card {
    id: tile

    property string iconName: ""
    property string title: ""
    property string caption: ""
    property string target: ""
    property bool attention: false

    clickable: true
    highlighted: attention
    padding: 16
    implicitWidth: 220
    implicitHeight: row.implicitHeight + padding * 2
    Layout.fillWidth: true
    Accessible.name: title
    Accessible.description: caption
    onClicked: Router.open(target)

    RowLayout {
        id: row
        width: parent.width
        spacing: 14

        Rectangle {
            Layout.preferredWidth: 40
            Layout.preferredHeight: 40
            radius: 12
            color: tile.attention ? Theme.accent : Theme.accentSoft
            KIcon {
                anchors.centerIn: parent
                name: tile.iconName
                size: 20
                color: tile.attention ? Theme.onAccent : Theme.accent
            }
        }
        ColumnLayout {
            spacing: 2
            Layout.fillWidth: true
            Text {
                text: tile.title
                color: Theme.text
                font.pixelSize: Theme.textBody + 1
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Text {
                text: tile.caption
                color: tile.attention ? Theme.accent : Theme.textMuted
                font.pixelSize: Theme.textBody - 1
                font.weight: tile.attention ? Font.Medium : Font.Normal
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
}
