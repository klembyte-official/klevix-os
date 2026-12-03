// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import org.klevix.ui

MenuItem {
    id: item

    property string iconName: ""
    property string iconSource: ""   // a full-colour app icon by name
    property string shortcutText: ""
    property bool danger: false

    implicitHeight: visible ? 34 : 0
    height: visible ? implicitHeight : 0
    leftPadding: 10
    rightPadding: 10
    font.family: Theme.font
    font.pixelSize: Theme.textBody

    arrow: KIcon {
        x: item.width - width - 10
        anchors.verticalCenter: parent.verticalCenter
        visible: item.subMenu !== null
        name: "go-next-symbolic"
        size: 14
        color: Theme.textMuted
    }
    indicator: Item {}

    contentItem: RowLayout {
        spacing: 10
        Item {
            Layout.preferredWidth: 18
            Layout.preferredHeight: 18
            KIcon {
                anchors.centerIn: parent
                visible: item.iconName.length > 0 && item.iconSource.length === 0
                name: item.iconName
                size: 16
                color: item.danger ? Theme.bad : Theme.textMuted
            }
            KIcon {
                anchors.centerIn: parent
                visible: item.iconSource.length > 0
                name: item.iconSource
                size: 18
                color: "transparent"
            }
        }
        Text {
            text: item.text
            color: item.danger ? Theme.bad : Theme.text
            font: item.font
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        Text {
            visible: item.shortcutText.length > 0
            text: item.shortcutText
            color: Theme.textFaint
            font.pixelSize: Theme.textSmall
            Layout.rightMargin: item.subMenu ? 16 : 0
        }
    }

    background: Rectangle {
        radius: Theme.radiusTiny
        color: item.highlighted && item.enabled ? Theme.wash(Theme.text, Theme.dark ? 0.08 : 0.06) : "transparent"
    }
    opacity: enabled ? 1 : 0.4
}
