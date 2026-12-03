// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A row of mutually exclusive choices: model is [{ value, label, icon? }].

import QtQuick
import org.klevix.ui

Rectangle {
    id: seg

    property var model: []
    property var value
    signal activated(var value)

    implicitWidth: row.implicitWidth + 8
    implicitHeight: 38
    radius: Theme.radiusSmall
    color: Theme.surfaceRaised
    border.width: 1
    border.color: Theme.line
    Accessible.role: Accessible.PageTabList

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            model: seg.model
            delegate: Rectangle {
                id: option
                required property var modelData
                readonly property bool active: seg.value === modelData.value
                width: Math.max(72, label.implicitWidth + (icon.visible ? 44 : 28))
                height: 30
                radius: Theme.radiusSmall - 3
                color: active ? Theme.accent : (mouse.containsMouse ? Theme.surfaceHover : "transparent")
                activeFocusOnTab: true
                Accessible.role: Accessible.PageTab
                Accessible.name: modelData.label
                Accessible.selected: active
                Keys.onSpacePressed: seg.activated(modelData.value)
                Keys.onReturnPressed: seg.activated(modelData.value)
                border.width: activeFocus ? 2 : 0
                border.color: Theme.text
                Behavior on color { ColorAnimation { duration: Theme.fast } }
                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    KIcon {
                        id: icon
                        visible: !!option.modelData.icon
                        name: option.modelData.icon || ""
                        size: 14
                        color: option.active ? Theme.onAccent : Theme.textMuted
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        id: label
                        text: option.modelData.label
                        color: option.active ? Theme.onAccent : Theme.text
                        font.pixelSize: Theme.textBody
                        font.weight: option.active ? Font.DemiBold : Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: seg.activated(option.modelData.value)
                }
            }
        }
    }
}
