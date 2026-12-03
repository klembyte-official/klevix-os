// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A drive in the sidebar: name, how full it is, and eject for removable ones.

import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.klevix.ui

T.ItemDelegate {
    id: control

    property var drive: ({})
    property bool selected: false
    signal eject()
    signal middleClicked()
    signal dropped(var drop)
    signal dragEntered(var drag)

    readonly property real used: drive.total > 0 ? 1 - drive.free / drive.total : 0

    implicitHeight: 54
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: drive.name + ", " + Explorer.formatBytes(drive.free) + " free"

    background: Rectangle {
        radius: Theme.radiusSmall
        color: drop.containsDrag ? Theme.wash(Theme.accent, 0.24)
             : control.selected ? Theme.wash(Theme.text, Theme.dark ? 0.07 : 0.06)
             : control.hovered ? Theme.wash(Theme.text, Theme.dark ? 0.04 : 0.035) : "transparent"
        border.width: control.visualFocus ? 2 : 0
        border.color: Theme.accent
        Rectangle {
            width: 3
            height: control.selected ? 18 : 0
            radius: 2
            color: Theme.accent
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    contentItem: RowLayout {
        spacing: 12
        Item { Layout.preferredWidth: 4 }
        KIcon {
            name: control.drive.icon || "drive-harddisk-symbolic"
            size: 18
            color: control.selected ? Theme.accent : Theme.textMuted
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: 2
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5
            Text {
                Layout.fillWidth: true
                text: control.drive.name || ""
                color: control.selected ? Theme.text : Theme.textMuted
                font.pixelSize: Theme.textBody
                font.weight: control.selected ? Font.DemiBold : Font.Medium
                elide: Text.ElideRight
            }
            Bar {
                Layout.fillWidth: true
                implicitHeight: 4
                value: control.used
            }
            Text {
                Layout.fillWidth: true
                text: Explorer.formatBytes(control.drive.free) + " free of " + Explorer.formatBytes(control.drive.total)
                color: Theme.textFaint
                font.pixelSize: Theme.textSmall
                elide: Text.ElideRight
            }
        }
        ToolIcon {
            visible: !!control.drive.removable
            implicitWidth: 28
            implicitHeight: 28
            iconName: "media-eject-symbolic"
            tip: "Eject " + (control.drive.name || "")
            onClicked: control.eject()
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.MiddleButton
        onClicked: control.middleClicked()
    }
    DropArea {
        id: drop
        anchors.fill: parent
        onEntered: drag => control.dragEntered(drag)
        onDropped: drop => control.dropped(drop)
    }
}
