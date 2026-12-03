// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Klevix account: optional. Sign in by approving a code on any device
// (no password is typed here); the device token stays in the keyring.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    property Item shell

    title: "Klevix account"
    subtitle: Api.signedIn ? "Signed in on this PC." : "Optional. Klevix works fully without one."

    readonly property var roleNames: ({
        admin: "Admin", moderator: "Moderator", os_developer: "Klevix developer", verified_developer: "Verified developer",
        developer: "Developer", tester: "Tester", support_helper: "Support helper", translator: "Translator",
        donor: "Supporter", member: "Member"
    })

    // --- Signed in ------------------------------------------------------------------------

    Card {
        Layout.fillWidth: true
        visible: Api.signedIn
        padding: 28
        implicitHeight: profileRow.implicitHeight + 56
        RowLayout {
            id: profileRow
            width: parent.width
            spacing: 22
            Rectangle {
                width: 76
                height: 76
                radius: 38
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.lighter(Theme.accent, 1.2) }
                    GradientStop { position: 1; color: Theme.ember }
                }
                Text {
                    anchors.centerIn: parent
                    text: (Api.user.username || "?").charAt(0).toUpperCase()
                    color: "white"
                    font.family: Theme.display
                    font.pixelSize: 34
                    font.weight: Font.Bold
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: Api.user.username || "Klevix account"
                    color: Theme.text
                    font.family: Theme.display
                    font.pixelSize: Theme.title
                    font.weight: Font.DemiBold
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: Api.user.roles || []
                        delegate: Badge {
                            required property string modelData
                            text: page.roleNames[modelData] || modelData
                            tone: modelData === "member" ? "neutral" : "accent"
                        }
                    }
                }
            }
            KButton {
                text: "Your account online"
                onClicked: Desktop.openUrl(Api.user.profile_url && String(Api.user.profile_url).startsWith("https://")
                                           ? Api.user.profile_url : "https://klevix.klembyte.com/account")
            }
            KButton {
                text: "Sign out"
                kind: "danger"
                onClicked: {
                    Api.signOut()
                    Notifier.show("Signed out. This PC was removed from your account.", "good")
                }
            }
        }
    }

    // --- Sign in -------------------------------------------------------------------------

    Card {
        Layout.fillWidth: true
        visible: !Api.signedIn
        padding: 28
        implicitHeight: signCol.implicitHeight + 56
        clip: true

        Glow {
            width: 380
            height: 380
            x: parent.width - 220
            y: -200
            color: Theme.accent
        }

        ColumnLayout {
            id: signCol
            width: parent.width
            spacing: 18

            RowLayout {
                visible: Api.loginState !== "waiting"
                spacing: 22
                Layout.fillWidth: true
                Image {
                    source: Theme.dark ? "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark.svg"
                                       : "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark-ember.svg"
                    sourceSize: Qt.size(128, 128)
                    Layout.preferredWidth: 60
                    Layout.preferredHeight: 60
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: "Sign in to Klevix"
                        color: Theme.text
                        font.family: Theme.display
                        font.pixelSize: Theme.title
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: "Rate apps, follow your bug reports, and join the tester channel. You approve this PC on the Klevix website; no password is typed here."
                        color: Theme.textMuted
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
                KButton {
                    text: "Sign in"
                    kind: "primary"
                    busy: Api.loginState === "starting"
                    enabled: Api.loginState !== "starting"
                    onClicked: Api.startSignIn()
                }
            }

            Banner {
                Layout.fillWidth: true
                visible: Api.loginState === "error"
                tone: "bad"
                text: Api.loginError
            }
            Banner {
                Layout.fillWidth: true
                visible: Api.loginState === "done"
                tone: "good"
                text: "This PC is now linked to your Klevix account."
            }

            RowLayout {
                visible: Api.loginState === "waiting"
                Layout.fillWidth: true
                spacing: 32

                Loader {
                    id: qr
                    Layout.preferredWidth: 180
                    Layout.preferredHeight: 180
                    source: Qt.resolvedUrl("QrCode.qml")
                    onLoaded: item.content = Qt.binding(() => Api.verificationUriComplete)
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        text: "Approve this PC"
                        color: Theme.text
                        font.family: Theme.display
                        font.pixelSize: Theme.title
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: (qr.status === Loader.Ready ? "Scan the code with your phone, or go to " : "Go to ")
                              + Api.verificationUri.replace(/^https:\/\//, "") + " and enter:"
                        color: Theme.textMuted
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Rectangle {
                        Layout.topMargin: 4
                        implicitWidth: code.implicitWidth + 40
                        implicitHeight: 64
                        radius: Theme.radius
                        color: Theme.surfaceRaised
                        border.width: 1
                        border.color: Theme.accentLine
                        Text {
                            id: code
                            anchors.centerIn: parent
                            text: Api.userCode
                            color: Theme.text
                            font.family: Theme.display
                            font.pixelSize: 30
                            font.weight: Font.Bold
                            font.letterSpacing: 6
                            Accessible.name: "Code " + Api.userCode.split("").join(" ")
                        }
                    }
                    RowLayout {
                        Layout.topMargin: 6
                        spacing: 10
                        Spinner { size: 16 }
                        Text { text: "Waiting for approval…"; color: Theme.textMuted }
                        Item { Layout.fillWidth: true }
                        KButton { text: "Open in browser"; onClicked: Desktop.openUrl(Api.verificationUriComplete) }
                        KButton { text: "Cancel"; kind: "ghost"; onClicked: Api.cancelSignIn() }
                    }
                }
            }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: page.width > 900 ? 3 : 1
        columnSpacing: 16
        rowSpacing: 16
        Repeater {
            model: [
                { icon: "starred-symbolic", title: "Rate and review", text: "Share what you think of apps in the Klevix store." },
                { icon: "tools-report-bug-symbolic", title: "Follow your reports", text: "See replies to the bugs you reported." },
                { icon: "security-high-symbolic", title: "Private by default", text: "Signing in shares nothing about this PC. Remove it any time on the website." }
            ]
            delegate: Card {
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: perkCol.implicitHeight + 40
                ColumnLayout {
                    id: perkCol
                    width: parent.width
                    spacing: 8
                    KIcon { name: modelData.icon; size: 22; color: Theme.accent }
                    Text { text: modelData.title; color: Theme.text; font.weight: Font.DemiBold; Layout.topMargin: 4 }
                    Text { text: modelData.text; color: Theme.textMuted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                }
            }
        }
    }
}
