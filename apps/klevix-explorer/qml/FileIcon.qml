// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A file's icon from the icon theme, or a small thumbnail for pictures
// (decoded in the background at the shown size, kept in Qt's image cache).

import QtQuick
import QtQuick.Controls.impl as Impl
import org.klevix.ui

Item {
    id: root

    property string iconName: "unknown"
    property string path: ""
    property bool thumbnail: false
    property bool symlink: false
    property int size: 64

    implicitWidth: size
    implicitHeight: size

    readonly property bool showThumb: thumbnail && size >= 32 && thumb.status !== Image.Error

    // Small sizes of the theme's folder icons are monochrome: take the
    // 32 px (full colour) picture and scale it down.
    Impl.IconImage {
        anchors.centerIn: parent
        visible: !root.showThumb || thumb.status !== Image.Ready
        name: root.iconName
        width: root.size
        height: root.size
        sourceSize: Qt.size(Math.max(32, root.size), Math.max(32, root.size))
        fillMode: Image.PreserveAspectFit
        smooth: true
        color: "transparent"
    }

    Rectangle {
        visible: root.showThumb && thumb.status === Image.Ready
        anchors.centerIn: thumb
        width: thumb.paintedWidth + 4
        height: thumb.paintedHeight + 4
        radius: 4
        color: Theme.dark ? "#0E1320" : "#FFFFFF"
        border.width: 1
        border.color: Theme.line
    }

    Image {
        id: thumb
        anchors.fill: parent
        anchors.margins: 2
        property bool active: root.thumbnail && root.size >= 32
        source: active ? Explorer.fileUrl(root.path) : ""
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        asynchronous: true
        cache: true
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: false
        visible: status === Image.Ready
    }

    // Links get a small arrow, like everywhere else on the desktop.
    Rectangle {
        visible: root.symlink
        width: Math.max(10, Math.round(root.size / 3.6))
        height: width
        radius: width / 2
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.size >= 32 ? 4 : -2
        color: Theme.accent
        border.width: 1
        border.color: Theme.background
        Text {
            anchors.centerIn: parent
            text: "↗"
            color: Theme.onAccent
            font.pixelSize: Math.round(parent.width * 0.78)
            font.weight: Font.Bold
        }
    }
}
