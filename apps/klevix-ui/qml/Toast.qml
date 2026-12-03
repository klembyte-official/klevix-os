// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A short message at the bottom of the window. Any page shows one with
// Notifier.show("text") or Notifier.show("text", "bad").

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Rectangle {
    id: toast

    property string tone: "good"

    implicitWidth: Math.min(560, row.implicitWidth + 36)
    implicitHeight: row.implicitHeight + 24
    radius: Theme.radius
    color: Theme.dark ? "#232C44" : "#FFFFFF"
    border.width: 1
    border.color: Theme.lineStrong
    opacity: 0
    visible: opacity > 0
    Accessible.role: Accessible.AlertMessage
    Accessible.name: message.text

    Connections {
        target: Notifier
        function onShow(text, tone) {
            message.text = text
            toast.tone = tone || "good"
            toast.opacity = 1
            hide.restart()
        }
    }
    Timer { id: hide; interval: 4000; onTriggered: toast.opacity = 0 }
    Behavior on opacity { NumberAnimation { duration: Theme.normal } }

    RowLayout {
        id: row
        anchors.centerIn: parent
        width: Math.min(implicitWidth, 524)
        spacing: 12
        Rectangle {
            width: 8
            height: 8
            radius: 4
            color: toast.tone === "bad" ? Theme.bad : toast.tone === "warning" ? Theme.warning : Theme.good
        }
        Text {
            id: message
            color: Theme.text
            font.pixelSize: Theme.textBody
            wrapMode: Text.WordWrap
            Layout.maximumWidth: 480
        }
    }
}
