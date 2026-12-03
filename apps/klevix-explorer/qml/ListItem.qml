// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// One row in the list view: name, modified (or deleted), type (or the
// folder, for search results and the trash) and size.

import QtQuick
import org.klevix.ui

Item {
    id: row

    required property int index
    required property string name
    required property string path
    required property string iconName
    required property bool isDir
    required property bool isHidden
    required property bool isSymlink
    required property bool selected
    required property string modifiedText
    required property string deletedText
    required property string typeName
    required property string sizeText
    required property string folder
    property Item tab

    readonly property bool cut: !!tab && tab.cutSet[path] === true
    readonly property bool renaming: !!tab && tab.renamingPath === path
    readonly property bool dropTarget: drop.containsDrag
    readonly property bool showFolder: !!tab && (tab.isTrash || tab.model.searchMode)

    width: ListView.view ? ListView.view.width : 600
    height: 34

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        radius: Theme.radiusTiny + 1
        color: row.dropTarget ? Theme.wash(Theme.accent, 0.28)
             : row.selected ? Theme.accentSoft
             : mouse.containsMouse ? Theme.wash(Theme.text, Theme.dark ? 0.05 : 0.04)
             : row.index % 2 ? Theme.wash(Theme.text, Theme.dark ? 0.015 : 0.02) : "transparent"
        border.width: row.selected || row.dropTarget ? 1 : 0
        border.color: Theme.accentLine
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: 14
        spacing: 0

        Item {
            width: Prefs.nameColumn
            height: parent.height
            FileIcon {
                id: icon
                anchors.verticalCenter: parent.verticalCenter
                size: 22
                iconName: row.iconName
                path: row.path
                symlink: row.isSymlink
                opacity: row.cut ? 0.45 : row.isHidden ? 0.6 : 1
            }
            Text {
                visible: !row.renaming
                anchors.left: icon.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: row.name
                color: row.isHidden || row.cut ? Theme.textMuted : Theme.text
                font.pixelSize: Theme.textBody
                elide: Text.ElideMiddle
            }
            Loader {
                active: row.renaming
                anchors.left: icon.right
                anchors.leftMargin: 6
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                z: 2
                sourceComponent: RenameField {
                    originalName: row.name
                    isDir: row.isDir
                    onCommit: name => row.tab.commitRename(row.path, name)
                    onCancelled: row.tab.cancelRename()
                }
            }
        }
        Text {
            width: 170
            anchors.verticalCenter: parent.verticalCenter
            text: row.tab && row.tab.isTrash ? row.deletedText : row.modifiedText
            color: Theme.textMuted
            font.pixelSize: Theme.textBody
            elide: Text.ElideRight
            rightPadding: 12
        }
        Text {
            width: row.showFolder ? Math.max(160, row.width - Prefs.nameColumn - 170 - 110 - 30) : 170
            anchors.verticalCenter: parent.verticalCenter
            text: row.showFolder ? row.folder.replace(Places.home, "Home") : row.typeName
            color: Theme.textMuted
            font.pixelSize: Theme.textBody
            elide: row.showFolder ? Text.ElideMiddle : Text.ElideRight
            rightPadding: 12
        }
        Text {
            width: 96
            anchors.verticalCenter: parent.verticalCenter
            text: row.sizeText
            color: Theme.textMuted
            font.pixelSize: Theme.textBody
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: !row.renaming
        hoverEnabled: true
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: event => row.tab.itemPressed(row.index, event)
        onPositionChanged: event => row.tab.itemMoved(row.index, event, mouse)
        onReleased: event => row.tab.itemReleased(row.index, event)
        onDoubleClicked: event => { if (event.button === Qt.LeftButton) row.tab.activate(row.index) }
    }

    DropArea {
        id: drop
        anchors.fill: parent
        enabled: row.isDir && !!row.tab && !row.tab.isTrash && !row.selected
        onEntered: drag => row.tab.dragEntered(drag, row.path)
        onDropped: drop => row.tab.dropInto(drop, row.path)
    }
}
