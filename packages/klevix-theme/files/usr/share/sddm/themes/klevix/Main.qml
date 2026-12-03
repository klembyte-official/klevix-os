// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
// Klevix login screen (SDDM 0.21, Qt 6).
//
// The background is the wallpaper's light without the logo (rendered by
// build/branding/compose.py at 2560x1440: logo centred, 12 % of the width, at
// 30 % of the height). The logo is drawn here at exactly that spot, so the
// glow and the horizon sit under it at any screen size; the sign-in card
// floats below the horizon on frosted glass.

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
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
    readonly property color ember: "#E2581A"
    readonly property color mist: "#F5F7FB"
    readonly property color muted: highContrast ? "#F5F7FB" : "#9AA3B5"
    readonly property color danger: "#F2555A"
    readonly property string uiFont: "Inter"
    readonly property string displayFont: "Space Grotesk"

    property bool largeText: false
    property bool highContrast: false
    property bool otherUser: userModel.lastUser === ""
    readonly property real textScale: largeText ? 1.35 : 1.0
    property string message: ""
    property string userIcon: ""
    property string userRealName: ""

    // Where the background was composed for (see the header).
    readonly property real bgScale: Math.max(width / 2560, height / 1440)
    readonly property real bgOffsetY: (1440 * bgScale - height) / 2
    readonly property real logoWidth: 2560 * 0.12 * bgScale
    readonly property real logoCentreY: 1440 * 0.3 * bgScale - bgOffsetY
    readonly property real horizonY: 1440 * 0.447 * bgScale - bgOffsetY

    Connections {
        target: sddm
        function onLoginFailed() {
            root.message = "That password did not work. Try again."
            password.text = ""
            password.forceActiveFocus()
            shake.restart()
        }
    }

    // The last user's picture and full name, from SDDM's user list.
    Repeater {
        model: userModel
        delegate: Item {
            required property string name
            required property string realName
            required property string icon
            Component.onCompleted: {
                if (name === userModel.lastUser) {
                    root.userIcon = icon
                    root.userRealName = realName
                }
            }
        }
    }

    Image {
        id: background
        anchors.fill: parent
        source: "background.png"
        fillMode: Image.PreserveAspectCrop
        visible: !root.highContrast
        asynchronous: false
        smooth: true
    }

    Image {
        id: logo
        source: "klevix-logo-stacked-on-dark.svg"
        width: root.logoWidth
        height: width * 354.1 / 314.6
        x: (root.width - width) / 2
        y: root.logoCentreY - height / 2
        sourceSize.width: width * 2
        fillMode: Image.PreserveAspectFit
        smooth: true
        Accessible.ignored: true
    }

    // Clock, top left.
    ColumnLayout {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 56
        spacing: 2
        Label {
            id: clock
            color: root.mist
            font.family: root.displayFont
            font.pixelSize: 72 * root.textScale
            font.weight: Font.Medium
            font.letterSpacing: -1
        }
        Label {
            id: date
            color: root.muted
            font.family: root.uiFont
            font.pixelSize: 20 * root.textScale
        }
        Timer {
            interval: 1000
            running: true
            repeat: true
            triggeredOnStart: true
            onTriggered: {
                const now = new Date()
                clock.text = Qt.formatTime(now, "HH:mm")
                date.text = Qt.formatDate(now, "dddd d MMMM")
            }
        }
    }

    // The sign-in card: frosted glass under the horizon.
    Item {
        id: card
        width: Math.min(root.width - 48, 400 * root.textScale)
        height: form.implicitHeight + 56
        x: (root.width - width) / 2
        y: Math.min(root.horizonY + 40, root.height - height - 120)

        ShaderEffectSource {
            id: behind
            anchors.fill: parent
            sourceItem: background
            sourceRect: Qt.rect(card.x, card.y, card.width, card.height)
            visible: false
        }
        Rectangle {
            id: cardShape
            anchors.fill: parent
            radius: 20
            visible: false
            layer.enabled: true
        }
        MultiEffect {
            anchors.fill: parent
            source: behind
            visible: !root.highContrast
            blurEnabled: true
            blur: 1.0
            blurMax: 48
            saturation: 0.2
            maskEnabled: true
            maskSource: cardShape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
        Rectangle {
            anchors.fill: parent
            radius: 20
            color: root.highContrast ? root.night : Qt.rgba(0.082, 0.106, 0.169, 0.62)
            border.width: 1
            border.color: root.highContrast ? root.mist : Qt.rgba(1, 1, 1, 0.08)
        }

        ColumnLayout {
            id: form
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 28
            spacing: 12
            transform: Translate { id: nudge }
            // A short shake when the password is wrong.
            SequentialAnimation {
                id: shake
                NumberAnimation { target: nudge; property: "x"; to: -10; duration: 50 }
                NumberAnimation { target: nudge; property: "x"; to: 10; duration: 80 }
                NumberAnimation { target: nudge; property: "x"; to: -6; duration: 70 }
                NumberAnimation { target: nudge; property: "x"; to: 0; duration: 60 }
            }

            // Picture (or initial) and name of the last user.
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 76 * root.textScale
                Layout.preferredHeight: Layout.preferredWidth
                radius: width / 2
                color: root.spark
                visible: !root.otherUser
                clip: true
                Label {
                    anchors.centerIn: parent
                    visible: face.status !== Image.Ready
                    text: (root.userRealName || userModel.lastUser).charAt(0).toUpperCase()
                    color: root.night
                    font.family: root.displayFont
                    font.pixelSize: parent.width * 0.45
                    font.weight: Font.DemiBold
                }
                Image {
                    id: face
                    anchors.fill: parent
                    source: root.userIcon
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(width * 2, height * 2)
                    visible: status === Image.Ready
                }
            }
            Label {
                Layout.alignment: Qt.AlignHCenter
                visible: !root.otherUser
                text: root.userRealName || userModel.lastUser
                color: root.mist
                font.family: root.displayFont
                font.pixelSize: 24 * root.textScale
                font.weight: Font.DemiBold
                Layout.bottomMargin: 6
            }

            TextField {
                id: user
                Layout.fillWidth: true
                visible: root.otherUser
                text: userModel.lastUser
                placeholderText: "User name"
                color: root.mist
                placeholderTextColor: root.muted
                font.family: root.uiFont
                font.pixelSize: 16 * root.textScale
                leftPadding: 16
                topPadding: 13
                bottomPadding: 13
                Accessible.name: "User name"
                background: Rectangle {
                    radius: 14
                    color: Qt.rgba(0.043, 0.059, 0.102, 0.7)
                    border.width: user.activeFocus ? 2 : 1
                    border.color: user.activeFocus ? root.spark : root.line
                }
                Keys.onReturnPressed: password.forceActiveFocus()
                Keys.onEnterPressed: password.forceActiveFocus()
            }
            TextField {
                id: password
                Layout.fillWidth: true
                echoMode: TextInput.Password
                placeholderText: "Password"
                color: root.mist
                placeholderTextColor: root.muted
                font.family: root.uiFont
                font.pixelSize: 16 * root.textScale
                leftPadding: 16
                topPadding: 13
                bottomPadding: 13
                Accessible.name: "Password"
                background: Rectangle {
                    radius: 14
                    color: Qt.rgba(0.043, 0.059, 0.102, 0.7)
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
                font.family: root.uiFont
                font.pixelSize: 16 * root.textScale
                font.weight: Font.DemiBold
                topPadding: 13
                bottomPadding: 13
                Accessible.name: "Sign in"
                contentItem: Label {
                    text: loginButton.text
                    font: loginButton.font
                    color: root.night
                    horizontalAlignment: Text.AlignHCenter
                }
                background: Rectangle {
                    radius: 14
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: loginButton.down ? root.ember : root.spark }
                        GradientStop { position: 1.0; color: loginButton.down ? "#C94C14" : root.ember }
                    }
                    border.width: loginButton.activeFocus ? 2 : 0
                    border.color: root.mist
                }
                onClicked: root.login()
            }
            Label {
                text: root.message
                visible: text.length > 0
                color: root.danger
                font.family: root.uiFont
                font.pixelSize: 14 * root.textScale
                Layout.alignment: Qt.AlignHCenter
                wrapMode: Text.WordWrap
                Layout.maximumWidth: form.width
            }
            Label {
                text: keyboard.capsLock ? "Caps Lock is on" : ""
                visible: text.length > 0
                color: root.spark
                font.family: root.uiFont
                font.pixelSize: 13 * root.textScale
                Layout.alignment: Qt.AlignHCenter
            }
            Button {
                id: switchUser
                Layout.alignment: Qt.AlignHCenter
                visible: userModel.lastUser !== ""
                text: root.otherUser ? "Back to " + (root.userRealName || userModel.lastUser) : "Another user"
                flat: true
                font.family: root.uiFont
                font.pixelSize: 13 * root.textScale
                contentItem: Label {
                    text: switchUser.text
                    font: switchUser.font
                    color: switchUser.activeFocus || switchUser.hovered ? root.mist : root.muted
                    horizontalAlignment: Text.AlignHCenter
                }
                background: Rectangle {
                    radius: 8
                    color: "transparent"
                    border.width: switchUser.activeFocus ? 1 : 0
                    border.color: root.spark
                }
                onClicked: {
                    root.otherUser = !root.otherUser
                    user.text = root.otherUser ? "" : userModel.lastUser
                    if (root.otherUser)
                        user.forceActiveFocus()
                    else
                        password.forceActiveFocus()
                }
            }
        }
    }

    function login() {
        root.message = ""
        sddm.login(user.text, password.text, sessionModel.lastIndex)
    }

    component GlassButton: Button {
        id: glass
        font.family: root.uiFont
        font.pixelSize: 14 * root.textScale
        leftPadding: 16
        rightPadding: 16
        topPadding: 10
        bottomPadding: 10
        Accessible.name: text
        contentItem: Label { text: glass.text; font: glass.font; color: root.mist }
        background: Rectangle {
            radius: 12
            color: glass.down ? Qt.rgba(1, 1, 1, 0.14) : glass.hovered ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(1, 1, 1, 0.06)
            border.width: glass.activeFocus ? 2 : 1
            border.color: glass.activeFocus ? root.spark : (root.highContrast ? root.mist : Qt.rgba(1, 1, 1, 0.1))
        }
    }

    // Accessibility, bottom left (also Ctrl+Alt+A).
    RowLayout {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 32
        spacing: 10
        GlassButton {
            id: access
            text: "Accessibility"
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
            font.family: root.uiFont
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
        GlassButton {
            text: "Restart"
            visible: sddm.canReboot
            onClicked: sddm.reboot()
        }
        GlassButton {
            text: "Shut down"
            visible: sddm.canPowerOff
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
