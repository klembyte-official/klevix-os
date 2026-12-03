// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
// Klevix login screen (SDDM, Qt 6).

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: night

    readonly property color night: "#0B0F1A"
    readonly property color raised: "#151B2B"
    readonly property color line: highContrast ? "#F5F7FB" : "#2A3550"
    readonly property color spark: "#FF7A2F"
    readonly property color mist: "#F5F7FB"
    readonly property color muted: highContrast ? "#F5F7FB" : "#9AA3B5"
    readonly property color danger: "#F2555A"

    property bool largeText: false
    property bool highContrast: false
    readonly property real textScale: largeText ? 1.35 : 1.0
    property string message: ""

    Connections {
        target: sddm
        function onLoginFailed() {
            root.message = "That password did not work. Try again."
            password.text = ""
            password.forceActiveFocus()
        }
    }

    // A soft Spark glow behind the logo.
    Rectangle {
        anchors.centerIn: parent
        width: parent.height * 1.1
        height: width
        radius: width / 2
        visible: !root.highContrast
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#00FF7A2F" }
            GradientStop { position: 0.5; color: "#10FF7A2F" }
            GradientStop { position: 1.0; color: "#00FF7A2F" }
        }
    }

    ColumnLayout {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 48
        spacing: 0
        Label {
            id: clock
            Layout.alignment: Qt.AlignRight
            color: root.mist
            font.family: "Inter"
            font.pixelSize: 56 * root.textScale
            font.weight: Font.Light
        }
        Label {
            id: date
            Layout.alignment: Qt.AlignRight
            color: root.muted
            font.family: "Inter"
            font.pixelSize: 18 * root.textScale
        }
        Timer {
            interval: 10000
            running: true
            repeat: true
            triggeredOnStart: true
            onTriggered: {
                clock.text = Qt.formatTime(new Date(), "HH:mm")
                date.text = Qt.formatDate(new Date(), "dddd d MMMM")
            }
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: 380 * root.textScale
        spacing: 14

        Image {
            source: "klevix-logo-stacked-on-dark.svg"
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 180 * root.textScale
            Layout.preferredHeight: 180 * root.textScale * 354 / 315
            sourceSize.width: 360
            fillMode: Image.PreserveAspectFit
            Layout.bottomMargin: 24
        }

        TextField {
            id: user
            Layout.fillWidth: true
            text: userModel.lastUser
            placeholderText: "User name"
            color: root.mist
            placeholderTextColor: root.muted
            font.family: "Inter"
            font.pixelSize: 16 * root.textScale
            leftPadding: 16
            topPadding: 12
            bottomPadding: 12
            background: Rectangle {
                radius: 12
                color: root.raised
                border.width: user.activeFocus ? 2 : 1
                border.color: user.activeFocus ? root.spark : root.line
            }
            Keys.onReturnPressed: password.forceActiveFocus()
        }
        TextField {
            id: password
            Layout.fillWidth: true
            echoMode: TextInput.Password
            placeholderText: "Password"
            color: root.mist
            placeholderTextColor: root.muted
            font.family: "Inter"
            font.pixelSize: 16 * root.textScale
            leftPadding: 16
            topPadding: 12
            bottomPadding: 12
            background: Rectangle {
                radius: 12
                color: root.raised
                border.width: password.activeFocus ? 2 : 1
                border.color: password.activeFocus ? root.spark : root.line
            }
            Keys.onReturnPressed: root.login()
            Keys.onEnterPressed: root.login()
        }
        Button {
            id: loginButton
            Layout.fillWidth: true
            text: "Sign in"
            font.family: "Inter"
            font.pixelSize: 16 * root.textScale
            font.weight: Font.DemiBold
            topPadding: 12
            bottomPadding: 12
            contentItem: Label {
                text: loginButton.text
                font: loginButton.font
                color: root.night
                horizontalAlignment: Text.AlignHCenter
            }
            background: Rectangle {
                radius: 12
                color: loginButton.down ? "#E2581A" : root.spark
                border.width: loginButton.activeFocus ? 2 : 0
                border.color: root.mist
            }
            onClicked: root.login()
        }
        Label {
            text: root.message
            visible: text.length > 0
            color: root.danger
            font.family: "Inter"
            font.pixelSize: 14 * root.textScale
            Layout.alignment: Qt.AlignHCenter
        }
        Label {
            text: keyboard.capsLock ? "Caps Lock is on" : ""
            visible: text.length > 0
            color: root.spark
            font.family: "Inter"
            font.pixelSize: 13 * root.textScale
            Layout.alignment: Qt.AlignHCenter
        }
    }

    function login() {
        root.message = ""
        sddm.login(user.text, password.text, sessionModel.lastIndex)
    }

    // Accessibility, bottom left (also Ctrl+Alt+A).
    RowLayout {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 32
        spacing: 10
        Button {
            id: access
            text: "Accessibility"
            font.family: "Inter"
            font.pixelSize: 14 * root.textScale
            contentItem: Label { text: access.text; font: access.font; color: root.mist }
            background: Rectangle {
                radius: 10
                color: root.raised
                border.width: access.activeFocus ? 2 : 1
                border.color: access.activeFocus ? root.spark : root.line
            }
            onClicked: accessMenu.open()
            Menu {
                id: accessMenu
                y: -height - 8
                MenuItem {
                    text: (root.largeText ? "✓ " : "") + "Larger text"
                    onTriggered: root.largeText = !root.largeText
                }
                MenuItem {
                    text: (root.highContrast ? "✓ " : "") + "High contrast"
                    onTriggered: root.highContrast = !root.highContrast
                }
            }
        }
        Label {
            text: "Ctrl+Alt+A"
            color: root.muted
            font.family: "Inter"
            font.pixelSize: 12 * root.textScale
        }
    }
    Shortcut {
        sequence: "Ctrl+Alt+A"
        onActivated: accessMenu.open()
    }

    // Power, bottom right.
    RowLayout {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 32
        spacing: 10
        Button {
            id: restart
            text: "Restart"
            visible: sddm.canReboot
            font.family: "Inter"
            font.pixelSize: 14 * root.textScale
            contentItem: Label { text: restart.text; font: restart.font; color: root.mist }
            background: Rectangle {
                radius: 10
                color: root.raised
                border.width: restart.activeFocus ? 2 : 1
                border.color: restart.activeFocus ? root.spark : root.line
            }
            onClicked: sddm.reboot()
        }
        Button {
            id: shutdown
            text: "Shut down"
            visible: sddm.canPowerOff
            font.family: "Inter"
            font.pixelSize: 14 * root.textScale
            contentItem: Label { text: shutdown.text; font: shutdown.font; color: root.mist }
            background: Rectangle {
                radius: 10
                color: root.raised
                border.width: shutdown.activeFocus ? 2 : 1
                border.color: shutdown.activeFocus ? root.spark : root.line
            }
            onClicked: sddm.powerOff()
        }
    }

    Component.onCompleted: {
        if (user.text.length > 0)
            password.forceActiveFocus()
        else
            user.forceActiveFocus()
    }
}
