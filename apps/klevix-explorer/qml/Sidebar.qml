// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The sidebar: your folders, the drives, and the trash. Middle-click opens a
// place in a new tab; files dropped on a place are moved (copied with Ctrl,
// or between drives) there, or to the trash.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import org.klevix.ui

Rectangle {
    id: sidebar

    property string currentPath: ""
    property Item tab               // the tab on screen, for drops
    signal open(string path)
    signal openInNewTab(string path)

    color: Theme.sidebar

    Rectangle {
        anchors.right: parent.right
        width: 1
        height: parent.height
        color: Theme.line
    }

    component Place: NavItem {
        id: place
        property string path
        property Item owner
        selected: !!owner && owner.currentPath === path
        onClicked: owner.open(path)
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.MiddleButton
            onClicked: place.owner.openInNewTab(place.path)
        }
        DropArea {
            id: placeDrop
            anchors.fill: parent
            onEntered: drag => { if (place.owner.tab) place.owner.tab.dragEntered(drag, place.path); else drag.accepted = false }
            onDropped: drop => { if (place.owner.tab) place.owner.tab.dropInto(drop, place.path) }
        }
        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusSmall
            color: Theme.wash(Theme.accent, 0.24)
            visible: placeDrop.containsDrag
        }
    }

    Flickable {
        anchors.fill: parent
        anchors.bottomMargin: trashItem.height + 20
        contentHeight: column.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        ColumnLayout {
            id: column
            x: 12
            y: 18
            width: parent.width - 24
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.bottomMargin: 16
                spacing: 12
                Image {
                    source: Theme.dark ? "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark.svg"
                                       : "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark-ember.svg"
                    sourceSize: Qt.size(64, 64)
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    fillMode: Image.PreserveAspectFit
                }
                Text {
                    text: "Explorer"
                    color: Theme.text
                    font.family: Theme.display
                    font.pixelSize: Theme.titleSmall
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            Repeater {
                model: Places.folders
                delegate: Place {
                    required property var modelData
                    Layout.fillWidth: true
                    label: modelData.label
                    iconName: modelData.icon
                    path: modelData.path
                    owner: sidebar
                }
            }

            SectionLabel {
                text: "Drives"
                Layout.leftMargin: 10
                Layout.topMargin: 18
                Layout.bottomMargin: 4
                font.pixelSize: Theme.textSmall
                color: Theme.textFaint
                visible: Places.drives.length > 0
            }

            Repeater {
                model: Places.drives
                delegate: DriveItem {
                    required property var modelData
                    Layout.fillWidth: true
                    drive: modelData
                    selected: sidebar.currentPath === modelData.path
                    onClicked: sidebar.open(modelData.path)
                    onMiddleClicked: sidebar.openInNewTab(modelData.path)
                    onEject: Places.eject(modelData.path)
                    onDragEntered: drag => { if (sidebar.tab) sidebar.tab.dragEntered(drag, modelData.path); else drag.accepted = false }
                    onDropped: drop => { if (sidebar.tab) sidebar.tab.dropInto(drop, modelData.path) }
                }
            }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: trashItem.top
        anchors.bottomMargin: 8
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        height: 1
        color: Theme.line
    }

    Place {
        id: trashItem
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 12
        label: "Trash"
        iconName: "user-trash-symbolic"
        path: "trash:/"
        owner: sidebar
    }
}
