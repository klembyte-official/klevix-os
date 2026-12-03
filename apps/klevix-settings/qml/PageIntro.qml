// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The card at the top of a page: a large icon, a sentence about the page,
// and its main action.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Card {
    id: intro

    property string iconName: ""
    property string title: ""
    property string text: ""
    property string actionText: ""
    property string actionIcon: ""
    property bool actionBusy: false
    property bool actionEnabled: true
    default property alias extra: extraSlot.data
    signal action()

    padding: 24
    implicitWidth: 320
    implicitHeight: row.implicitHeight + padding * 2
    Layout.fillWidth: true
    Accessible.name: title
    Accessible.description: text

    // A soft accent wash from the left edge, under the content.
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Qt.tint(Theme.surface, Theme.wash(Theme.accent, Theme.dark ? 0.12 : 0.07)) }
        GradientStop { position: 0.6; color: Theme.surface }
    }

    RowLayout {
        id: row
        width: parent.width
        spacing: 20

        Rectangle {
            Layout.preferredWidth: 56
            Layout.preferredHeight: 56
            Layout.alignment: Qt.AlignTop
            radius: 16
            color: Theme.accentSoft
            border.width: 1
            border.color: Theme.wash(Theme.accent, 0.25)
            KIcon {
                anchors.centerIn: parent
                name: intro.iconName
                size: 26
                color: Theme.accent
            }
        }

        ColumnLayout {
            spacing: 4
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            Text {
                text: intro.title
                color: Theme.text
                font.family: Theme.display
                font.pixelSize: Theme.titleSmall + 1
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                Accessible.role: Accessible.Heading
            }
            Text {
                visible: intro.text.length > 0
                text: intro.text
                color: Theme.textMuted
                font.pixelSize: Theme.textBody
                lineHeight: 1.15
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Item {
                id: extraSlot
                visible: children.length > 0
                Layout.fillWidth: true
                Layout.topMargin: 8
                implicitHeight: childrenRect.height
            }
        }

        KButton {
            visible: intro.actionText.length > 0
            kind: "primary"
            text: intro.actionText
            iconName: intro.actionIcon
            busy: intro.actionBusy
            enabled: intro.actionEnabled && !intro.actionBusy
            Layout.alignment: Qt.AlignVCenter
            onClicked: intro.action()
        }
    }
}
