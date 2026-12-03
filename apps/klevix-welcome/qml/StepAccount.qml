// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Step 5: the optional Klevix account, through the device-code sign-in:
// the user confirms a short code on klevix.klembyte.com from any device.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

FocusScope {
    id: step

    readonly property string state_: Api.signedIn ? "done" : Api.loginState
    readonly property string username: Api.user && Api.user.username ? Api.user.username : ""
    // The code as "ABCD EFGH": easier to read aloud and to type.
    readonly property string spacedCode: Api.userCode.replace(/[-\s]/g, "").split("").join(" ")
    readonly property string shortUri: Api.verificationUri.replace(/^https?:\/\//, "")

    component Perk: RowLayout {
        id: perk
        property string iconName: ""
        property string title: ""
        property string text: ""
        spacing: 14
        Layout.fillWidth: true
        Rectangle {
            width: 34
            height: 34
            radius: 10
            color: Theme.surfaceRaised
            Layout.alignment: Qt.AlignTop
            KIcon {
                anchors.centerIn: parent
                name: perk.iconName
                size: 17
                color: Theme.accent
            }
        }
        ColumnLayout {
            spacing: 2
            Layout.fillWidth: true
            Text {
                text: perk.title
                color: Theme.text
                font.pixelSize: Theme.textBody + 1
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            Text {
                text: perk.text
                color: Theme.textMuted
                font.pixelSize: Theme.textBody
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 14
        spacing: 0

        StepHeader {
            title: "Your Klevix account"
            subtitle: "Optional. Everything in Klevix works without one, and you can sign in later in Klevix Center."
        }

        Card {
            Layout.fillWidth: true
            Layout.topMargin: 24
            implicitHeight: 290
            padding: 0

            RowLayout {
                anchors.fill: parent
                spacing: 0

                // What an account gives
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 28
                    spacing: 22
                    Item { Layout.fillHeight: true }

                    Perk {
                        iconName: "rating"
                        title: "Review apps in the Store"
                        text: "Rate the apps you use and help others choose."
                    }
                    Perk {
                        iconName: "flag-symbolic"
                        title: "Join the tester channel"
                        text: "Try new Klevix features before everyone else."
                    }
                    Perk {
                        iconName: "computer-symbolic"
                        title: "See your devices"
                        text: "All your signed-in computers in one place."
                    }
                    Item { Layout.fillHeight: true }
                }

                Rectangle {
                    Layout.fillHeight: true
                    Layout.topMargin: 22
                    Layout.bottomMargin: 22
                    width: 1
                    color: Theme.line
                }

                // Sign-in
                Item {
                    Layout.preferredWidth: 330
                    Layout.fillHeight: true

                    // Not signed in yet (or the last try failed)
                    ColumnLayout {
                        anchors.centerIn: parent
                        width: parent.width - 52
                        spacing: 0
                        visible: step.state_ === "idle" || step.state_ === "error" || step.state_ === "starting"

                        Image {
                            source: Theme.dark ? "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark.svg"
                                               : "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark-ember.svg"
                            sourceSize: Qt.size(88, 88)
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            Layout.alignment: Qt.AlignHCenter
                            fillMode: Image.PreserveAspectFit
                            Accessible.ignored: true
                        }
                        Text {
                            text: "Sign in from your phone"
                            color: Theme.text
                            font.pixelSize: Theme.textLarge
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                            Layout.topMargin: 16
                        }
                        Text {
                            text: "You confirm a short code on the Klevix website. No password is typed here."
                            color: Theme.textMuted
                            font.pixelSize: Theme.textBody
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                            Layout.topMargin: 6
                        }
                        Text {
                            visible: step.state_ === "error"
                            text: Api.loginError.length ? Api.loginError : "Could not reach the Klevix website. Check your internet connection."
                            color: Theme.warning
                            font.pixelSize: Theme.textBody
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                            Layout.topMargin: 12
                        }
                        KButton {
                            kind: "primary"
                            text: step.state_ === "error" ? "Try again" : "Sign in"
                            iconName: "im-user-symbolic"
                            busy: step.state_ === "starting"
                            enabled: step.state_ !== "starting"
                            implicitHeight: 40
                            leftPadding: 24
                            rightPadding: 24
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 20
                            onClicked: Api.startSignIn()
                        }
                    }

                    // Waiting for the code to be confirmed
                    ColumnLayout {
                        anchors.centerIn: parent
                        width: parent.width - 44
                        spacing: 0
                        visible: step.state_ === "waiting"

                        Loader {
                            id: qr
                            active: step.state_ === "waiting" && Api.verificationUriComplete.length > 0
                            source: Qt.resolvedUrl("QrCode.qml")
                            visible: status === Loader.Ready
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 132
                            Layout.preferredHeight: visible ? 132 : 0
                            Layout.bottomMargin: visible ? 14 : 0
                            Accessible.name: "QR code for the sign-in page"
                            Binding {
                                target: qr.item
                                property: "content"
                                value: Api.verificationUriComplete
                                when: qr.status === Loader.Ready
                            }
                        }

                        Text {
                            text: "Go to " + step.shortUri + " and enter"
                            color: Theme.textMuted
                            font.pixelSize: Theme.textBody
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                        Text {
                            text: step.spacedCode
                            color: Theme.text
                            font.family: Theme.display
                            font.pixelSize: 32
                            font.weight: Font.Bold
                            font.letterSpacing: 2
                            horizontalAlignment: Text.AlignHCenter
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            Accessible.role: Accessible.StaticText
                            Accessible.name: "Code: " + step.spacedCode
                        }
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 10
                            spacing: 8
                            Spinner { size: 14 }
                            Text {
                                text: "Waiting for you to confirm"
                                color: Theme.textMuted
                                font.pixelSize: Theme.textBody - 1
                            }
                        }
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 10
                            spacing: 4
                            KButton {
                                kind: "ghost"
                                text: "Open link"
                                implicitHeight: 30
                                onClicked: Desktop.openUrl(Api.verificationUriComplete || Api.verificationUri)
                            }
                            KButton {
                                kind: "ghost"
                                text: "Copy code"
                                implicitHeight: 30
                                onClicked: {
                                    Desktop.copyText(Api.userCode)
                                    Notifier.show("Code copied.", "good")
                                }
                            }
                            KButton {
                                kind: "ghost"
                                text: "Cancel"
                                implicitHeight: 30
                                onClicked: Api.cancelSignIn()
                            }
                        }
                    }

                    // Signed in
                    ColumnLayout {
                        anchors.centerIn: parent
                        width: parent.width - 52
                        spacing: 0
                        visible: step.state_ === "done"

                        Rectangle {
                            width: 64
                            height: 64
                            radius: 32
                            Layout.alignment: Qt.AlignHCenter
                            gradient: Gradient {
                                GradientStop { position: 0; color: Qt.lighter(Theme.accent, 1.15) }
                                GradientStop { position: 1; color: Theme.ember }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: step.username.length ? step.username.charAt(0).toUpperCase() : "K"
                                color: "#FFFFFF"
                                font.family: Theme.display
                                font.pixelSize: 28
                                font.weight: Font.Bold
                            }
                            Rectangle {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: -2
                                width: 24
                                height: 24
                                radius: 12
                                color: Theme.good
                                border.width: 3
                                border.color: Theme.surface
                                KIcon {
                                    anchors.centerIn: parent
                                    name: "object-select-symbolic"
                                    size: 11
                                    color: "#0B0F1A"
                                }
                            }
                        }
                        Text {
                            text: "Signed in as " + (step.username.length ? step.username : "you")
                            color: Theme.text
                            font.pixelSize: Theme.textLarge
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                            Layout.topMargin: 16
                            Accessible.role: Accessible.StaticText
                            Accessible.name: text
                        }
                        Text {
                            text: "This computer now shows up under your devices."
                            color: Theme.textMuted
                            font.pixelSize: Theme.textBody
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                        }
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }
    }
}
