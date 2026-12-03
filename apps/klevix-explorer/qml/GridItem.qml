// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// One item in the grid view: a large icon or thumbnail and the name below.

import QtQuick
import org.klevix.ui

Item {
    id: cell

    required property int index
    required property string name
    required property string path
    required property string iconName
    required property bool isDir
    required property bool isHidden
    required property bool isSymlink
    required property bool thumbnail
    required property bool selected
    property Item tab

    readonly property bool cut: !!tab && tab.cutSet[path] === true
    readonly property bool renaming: !!tab && tab.renamingPath === path
    readonly property bool dropTarget: drop.containsDrag

    width: GridView.view ? GridView.view.cellWidth : 112
    height: GridView.view ? GridView.view.cellHeight : 132

    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: Theme.radiusSmall
        color: cell.dropTarget ? Theme.wash(Theme.accent, 0.28)
             : cell.selected ? Theme.accentSoft
             : mouse.containsMouse ? Theme.wash(Theme.text, Theme.dark ? 0.05 : 0.04) : "transparent"
        border.width: cell.selected || cell.dropTarget ? 1 : 0
        border.color: Theme.accentLine
        Behavior on color { ColorAnimation { duration: Theme.fast } }
    }

    FileIcon {
        id: icon
        anchors.horizontalCenter: parent.horizontalCenter
        y: 10
        size: 64
        iconName: cell.iconName
        path: cell.path
        thumbnail: cell.thumbnail
        symlink: cell.isSymlink
        opacity: cell.cut ? 0.45 : cell.isHidden ? 0.6 : 1
    }

    Text {
        id: label
        visible: !cell.renaming
        anchors.top: icon.bottom
        anchors.topMargin: 8
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 14
        text: cell.name
        color: cell.isHidden || cell.cut ? Theme.textMuted : Theme.text
        font.pixelSize: Theme.textBody
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    Loader {
        active: cell.renaming
        anchors.top: icon.bottom
        anchors.topMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 6
        z: 2
        sourceComponent: RenameField {
            originalName: cell.name
            isDir: cell.isDir
            horizontalAlignment: TextInput.AlignHCenter
            onCommit: name => cell.tab.commitRename(cell.path, name)
            onCancelled: cell.tab.cancelRename()
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        anchors.margins: 3
        enabled: !cell.renaming
        hoverEnabled: true
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: event => cell.tab.itemPressed(cell.index, event)
        onPositionChanged: event => cell.tab.itemMoved(cell.index, event, mouse)
        onReleased: event => cell.tab.itemReleased(cell.index, event)
        onDoubleClicked: event => { if (event.button === Qt.LeftButton) cell.tab.activate(cell.index) }
    }

    DropArea {
        id: drop
        anchors.fill: parent
        enabled: cell.isDir && !!cell.tab && !cell.tab.isTrash && !cell.selected
        onEntered: drag => cell.tab.dragEntered(drag, cell.path)
        onDropped: drop => cell.tab.dropInto(drop, cell.path)
    }
}
