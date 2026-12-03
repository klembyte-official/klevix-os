// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// An app icon from a URL or a theme icon name, with a lettered tile while it
// loads or when there is none.

import QtQuick
import org.klevix.ui

Item {
    id: icon

    property string source: ""   // https URL, or qrc: for icons built into the app
    property string iconName: "" // theme icon
    property string name: ""
    property int size: 56

    implicitWidth: size
    implicitHeight: size

    Rectangle {
        anchors.fill: parent
        radius: icon.size * 0.24
        visible: image.status !== Image.Ready && !themed.visible
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.lighter(Theme.accent, 1.15) }
            GradientStop { position: 1; color: Theme.ember }
        }
        Text {
            anchors.centerIn: parent
            text: icon.name.length ? icon.name.charAt(0).toUpperCase() : "?"
            color: "white"
            font.family: Theme.display
            font.pixelSize: icon.size * 0.45
            font.weight: Font.Bold
        }
    }

    Image {
        id: image
        anchors.fill: parent
        source: icon.source.startsWith("https://") || icon.source.startsWith("qrc:/") ? icon.source : ""
        sourceSize: Qt.size(icon.size * 2, icon.size * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
        mipmap: true
    }

    KIcon {
        id: themed
        anchors.fill: parent
        size: icon.size
        visible: icon.iconName.length > 0 && !image.source.toString().length
        name: icon.iconName
        color: "transparent"
    }
}
