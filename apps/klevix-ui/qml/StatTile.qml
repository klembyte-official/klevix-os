// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A status tile: icon and label on top, a big value, a caption, and room
// for a bar or a graph underneath.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Card {
    id: tile

    property string label: ""
    property string value: ""
    property string caption: ""
    property string iconName: ""
    property color tone: Theme.accent
    default property alias extra: extraSlot.data

    implicitHeight: col.implicitHeight + padding * 2
    Accessible.name: label + ": " + value + (caption ? ", " + caption : "")

    ColumnLayout {
        id: col
        width: parent.width
        spacing: 6

        RowLayout {
            spacing: 10
            Layout.fillWidth: true
            Rectangle {
                visible: tile.iconName.length > 0
                width: 30
                height: 30
                radius: 9
                color: Theme.wash(tile.tone, 0.15)
                KIcon {
                    anchors.centerIn: parent
                    name: tile.iconName
                    size: 16
                    color: tile.tone
                }
            }
            Text {
                text: tile.label
                color: Theme.textMuted
                font.pixelSize: Theme.textBody
                font.weight: Font.Medium
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }
        Text {
            text: tile.value
            color: Theme.text
            font.family: Theme.display
            font.pixelSize: 26
            font.weight: Font.DemiBold
            Layout.topMargin: 4
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
        Text {
            visible: tile.caption.length > 0
            text: tile.caption
            color: Theme.textMuted
            font.pixelSize: Theme.textSmall + 1
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
        Item {
            id: extraSlot
            Layout.fillWidth: true
            Layout.topMargin: children.length ? 6 : 0
            implicitHeight: childrenRect.height
        }
    }
}
