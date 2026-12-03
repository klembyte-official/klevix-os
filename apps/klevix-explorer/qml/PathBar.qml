// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The address bar: the path as clickable crumbs; click the empty part (or
// press Ctrl+L) to type a path, Enter to go there, Escape to cancel.

import QtQuick
import QtQuick.Templates as T
import org.klevix.ui

Rectangle {
    id: bar

    property string path: ""
    property string iconName: "folder-symbolic"
    readonly property bool editing: input.activeFocus
    signal navigate(string path)
    signal dropOnCrumb(var drop, string path)
    signal dragOnCrumb(var drag, string path)

    function edit() {
        input.text = path.startsWith("trash:") ? "trash:/" : path
        input.forceActiveFocus()
        input.selectAll()
    }

    implicitHeight: 36
    radius: Theme.radiusSmall
    color: Theme.surfaceRaised
    border.width: editing ? 2 : 1
    border.color: editing ? Theme.accent : Theme.line

    KIcon {
        id: icon
        anchors.left: parent.left
        anchors.leftMargin: 11
        anchors.verticalCenter: parent.verticalCenter
        name: bar.iconName
        size: 16
        color: Theme.textMuted
    }

    // Clicking beside the crumbs starts typing.
    MouseArea {
        anchors.fill: parent
        visible: !bar.editing
        cursorShape: Qt.IBeamCursor
        onClicked: bar.edit()
    }

    Item {
        id: crumbArea
        visible: !bar.editing
        anchors.left: icon.right
        anchors.leftMargin: 6
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        clip: true

        Row {
            id: crumbs
            // Long paths keep their end in view.
            x: Math.min(0, crumbArea.width - width)
            height: parent.height
            spacing: 0
            Repeater {
                id: crumbRepeater
                model: Places.crumbs(bar.path)
                delegate: Row {
                    id: crumb
                    required property var modelData
                    required property int index
                    height: crumbs.height
                    spacing: 0
                    KIcon {
                        visible: crumb.index > 0
                        anchors.verticalCenter: parent.verticalCenter
                        name: "go-next-symbolic"
                        size: 12
                        color: Theme.textFaint
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: label.implicitWidth + 16
                        height: 26
                        radius: Theme.radiusTiny
                        color: crumbDrop.containsDrag ? Theme.wash(Theme.accent, 0.28)
                             : crumbMouse.containsMouse ? Theme.wash(Theme.text, Theme.dark ? 0.07 : 0.06) : "transparent"
                        Text {
                            id: label
                            anchors.centerIn: parent
                            text: crumb.modelData.label
                            color: crumb.index === crumbRepeater.count - 1 ? Theme.text : Theme.textMuted
                            font.pixelSize: Theme.textBody
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            id: crumbMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: bar.navigate(crumb.modelData.path)
                        }
                        DropArea {
                            id: crumbDrop
                            anchors.fill: parent
                            onEntered: drag => bar.dragOnCrumb(drag, crumb.modelData.path)
                            onDropped: drop => bar.dropOnCrumb(drop, crumb.modelData.path)
                        }
                    }
                }
            }
        }
    }

    T.TextField {
        id: input
        visible: bar.editing
        anchors.left: icon.right
        anchors.leftMargin: 8
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        font.family: Theme.font
        font.pixelSize: Theme.textBody
        color: Theme.text
        selectionColor: Theme.accent
        selectedTextColor: Theme.onAccent
        selectByMouse: true
        background: null
        Accessible.name: "Path"
        Keys.onReturnPressed: { bar.navigate(text); focus = false }
        Keys.onEnterPressed: { bar.navigate(text); focus = false }
        Keys.onEscapePressed: focus = false
    }
}
