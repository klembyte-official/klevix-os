// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Step 1: the greeting.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

FocusScope {
    id: step

    // A wide, quiet accent glow behind the greeting.
    Glow {
        visible: !Theme.lite
        anchors.centerIn: column
        anchors.verticalCenterOffset: -150
        width: 520
        height: 520
        color: Theme.accent
        strength: Theme.dark ? 0.16 : 0.07
    }

    ColumnLayout {
        id: column
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -14
        width: parent.width
        spacing: 0

        Image {
            source: Theme.dark ? "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark.svg"
                               : "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark-ember.svg"
            sourceSize: Qt.size(144, 144)
            Layout.preferredWidth: 72
            Layout.preferredHeight: 72
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: 34
            fillMode: Image.PreserveAspectFit
            Accessible.role: Accessible.Graphic
            Accessible.name: "Klevix"
        }

        Text {
            text: "Welcome to Klevix,\n" + Wizard.firstName
            color: Theme.text
            font.family: Theme.display
            font.pixelSize: 52
            font.weight: Font.DemiBold
            font.letterSpacing: -1
            lineHeight: 1.02
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Accessible.role: Accessible.Heading
            Accessible.name: "Welcome to Klevix, " + Wizard.firstName
        }

        Text {
            text: "A fast, calm desktop that is yours from the first minute."
            color: Theme.textMuted
            font.pixelSize: 17
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Layout.topMargin: 18
        }

        KButton {
            id: start
            kind: "primary"
            text: "Get started"
            iconName: "go-next-symbolic"
            focus: true
            implicitHeight: 46
            leftPadding: 30
            rightPadding: 30
            font.pixelSize: Theme.textLarge
            LayoutMirroring.enabled: true
            LayoutMirroring.childrenInherit: true
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 40
            onClicked: Wizard.advance()
        }

        Text {
            text: "Takes about two minutes. You can change everything later in Settings."
            color: Theme.textFaint
            font.pixelSize: Theme.textBody - 1
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
            Layout.topMargin: 18
        }
    }
}
