// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A message strip. tone: "info", "good", "warning" or "bad".

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Rectangle {
    id: banner

    property string title: ""
    property string text: ""
    property string tone: "info"
    property string actionText: ""
    signal action()

    readonly property color ink: tone === "good" ? Theme.good : tone === "warning" ? Theme.warning
                               : tone === "bad" ? Theme.bad : Theme.info

    implicitHeight: row.implicitHeight + 28
    radius: Theme.radius
    color: Theme.wash(ink, Theme.dark ? 0.1 : 0.09)
    border.width: 1
    border.color: Theme.wash(ink, 0.3)
    Accessible.role: Accessible.AlertMessage
    Accessible.name: title + " " + text

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.margins: 14
        anchors.leftMargin: 16
        spacing: 14
        KIcon {
            name: banner.tone === "good" ? "emblem-ok-symbolic"
                : banner.tone === "info" ? "state-information-symbolic" : "state-warning-symbolic"
            size: 20
            color: banner.ink
            Layout.alignment: Qt.AlignTop
        }
        ColumnLayout {
            spacing: 2
            Layout.fillWidth: true
            Text {
                visible: banner.title.length > 0
                text: banner.title
                color: Theme.text
                font.weight: Font.DemiBold
                font.pixelSize: Theme.textBody
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Text {
                visible: banner.text.length > 0
                text: banner.text
                color: Theme.textMuted
                font.pixelSize: Theme.textBody
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
        KButton {
            visible: banner.actionText.length > 0
            text: banner.actionText
            onClicked: banner.action()
        }
    }
}
