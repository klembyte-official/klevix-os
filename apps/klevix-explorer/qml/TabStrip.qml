// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The tabs of a window: click to switch, middle-click or × to close, + (or
// Ctrl+T) for a new one. Dragging files onto a tab switches to it.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import org.klevix.ui

Item {
    id: strip

    property var model          // ListModel of { title, icon }
    property int currentIndex: 0
    signal activated(int index)
    signal closeRequested(int index)
    signal newTab()

    implicitHeight: 40

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 4

        Repeater {
            model: strip.model
            delegate: Rectangle {
                id: tabItem
                required property int index
                required property string title
                required property string icon
                readonly property bool current: index === strip.currentIndex
                readonly property bool closable: strip.model.count > 1

                Layout.fillWidth: true
                Layout.maximumWidth: 230
                Layout.minimumWidth: 90
                Layout.preferredHeight: 34
                Layout.alignment: Qt.AlignBottom
                radius: Theme.radiusSmall
                color: current ? Theme.surface : mouse.containsMouse ? Theme.wash(Theme.text, Theme.dark ? 0.05 : 0.04) : "transparent"
                border.width: current ? 1 : 0
                border.color: Theme.line
                Accessible.role: Accessible.PageTab
                Accessible.name: title
                Accessible.selected: current

                Rectangle {
                    visible: tabItem.current
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    height: 2
                    radius: 1
                    color: Theme.accent
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    onClicked: event => {
                        if (event.button === Qt.MiddleButton) { if (tabItem.closable) strip.closeRequested(tabItem.index) }
                        else strip.activated(tabItem.index)
                    }
                }
                DropArea {
                    anchors.fill: parent
                    onEntered: drag => { strip.activated(tabItem.index); drag.accepted = false }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 6
                    spacing: 8
                    KIcon {
                        name: tabItem.icon
                        size: 15
                        color: tabItem.current ? Theme.accent : Theme.textMuted
                    }
                    Text {
                        Layout.fillWidth: true
                        text: tabItem.title
                        color: tabItem.current ? Theme.text : Theme.textMuted
                        font.pixelSize: Theme.textBody
                        font.weight: tabItem.current ? Font.DemiBold : Font.Medium
                        elide: Text.ElideRight
                    }
                    ToolIcon {
                        visible: tabItem.closable && (tabItem.current || mouse.containsMouse || hovered)
                        implicitWidth: 24
                        implicitHeight: 24
                        iconName: "window-close-symbolic"
                        tip: "Close tab (Ctrl+W)"
                        onClicked: strip.closeRequested(tabItem.index)
                    }
                }
            }
        }

        ToolIcon {
            Layout.alignment: Qt.AlignVCenter
            iconName: "list-add-symbolic"
            tip: "New tab (Ctrl+T)"
            onClicked: strip.newTab()
        }
        Item { Layout.fillWidth: true }
    }
}
