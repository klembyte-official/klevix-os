// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.klevix.ui

T.ItemDelegate {
    id: control

    property string label: ""
    property string iconName: ""
    property string badge: ""
    property bool selected: false
    property bool compact: false

    implicitHeight: 40
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: label
    Accessible.role: Accessible.PageTab
    Accessible.selected: selected

    T.ToolTip.visible: compact && hovered
    T.ToolTip.text: label

    background: Rectangle {
        radius: Theme.radiusSmall
        color: control.selected ? Theme.wash(Theme.text, Theme.dark ? 0.07 : 0.06)
             : control.hovered ? Theme.wash(Theme.text, Theme.dark ? 0.04 : 0.035) : "transparent"
        border.width: control.visualFocus ? 2 : 0
        border.color: Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.fast } }

        Rectangle {
            width: 3
            height: control.selected ? 18 : 0
            radius: 2
            color: Theme.accent
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            Behavior on height { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
        }
    }

    contentItem: RowLayout {
        spacing: 12
        Item { Layout.preferredWidth: control.compact ? 10 : 4 }
        KIcon {
            name: control.iconName
            size: 18
            color: control.selected ? Theme.accent : Theme.textMuted
        }
        Text {
            visible: !control.compact
            text: control.label
            color: control.selected ? Theme.text : Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.textBody
            font.weight: control.selected ? Font.DemiBold : Font.Medium
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        Badge {
            visible: control.badge.length > 0 && !control.compact
            text: control.badge
            tone: "accent"
        }
    }
}
