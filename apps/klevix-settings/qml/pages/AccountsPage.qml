// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Accounts: the Klevix account (managed in Klevix Center) and the users of
// this computer (KDE's users page).

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    title: "Accounts"
    subtitle: "Your Klevix account and the people who use this computer"
    headerActions: SettingsSearch {}

    readonly property string username: Api.user && Api.user.username ? Api.user.username : ""
    readonly property var roles: Api.user && Api.user.roles ? Api.user.roles : []

    function openAccount() {
        if (!Desktop.startDetached("klevix-center", ["--page", "account"]))
            Notifier.show("Klevix Center isn't installed.", "bad")
    }

    SectionLabel { text: "Klevix account"; Layout.topMargin: 0 }

    Card {
        Layout.fillWidth: true
        implicitWidth: 320
        implicitHeight: accountRow.implicitHeight + padding * 2
        padding: 24
        Accessible.name: Api.signedIn ? "Klevix account, signed in as " + page.username : "Klevix account, not signed in"

        RowLayout {
            id: accountRow
            width: parent.width
            spacing: 18

            Rectangle {
                Layout.preferredWidth: 56
                Layout.preferredHeight: 56
                radius: 28
                gradient: Gradient {
                    GradientStop { position: 0; color: Api.signedIn ? Qt.lighter(Theme.accent, 1.15) : Theme.surfaceRaised }
                    GradientStop { position: 1; color: Api.signedIn ? Theme.ember : Theme.surfaceHover }
                }
                Text {
                    anchors.centerIn: parent
                    visible: Api.signedIn
                    text: page.username.length ? page.username.charAt(0).toUpperCase() : "K"
                    color: "white"
                    font.family: Theme.display
                    font.pixelSize: 24
                    font.weight: Font.Bold
                }
                KIcon {
                    anchors.centerIn: parent
                    visible: !Api.signedIn
                    name: "user-symbolic"
                    size: 26
                    color: Theme.textMuted
                }
            }

            ColumnLayout {
                spacing: 4
                Layout.fillWidth: true
                Text {
                    text: Api.signedIn ? (page.username || "Signed in") : "Not signed in"
                    color: Theme.text
                    font.family: Theme.display
                    font.pixelSize: Theme.titleSmall + 1
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Text {
                    text: Api.signedIn
                          ? "Signed in on this computer. Manage your devices and sign out in Klevix Center."
                          : "Optional. Sign in to join the forum and report bugs from this computer. Klevix works fully without an account."
                    color: Theme.textMuted
                    font.pixelSize: Theme.textBody
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                Flow {
                    visible: Api.signedIn && page.roles.length > 0
                    spacing: 6
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    Repeater {
                        model: page.roles
                        delegate: Badge {
                            required property string modelData
                            text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                            tone: modelData === "admin" ? "accent" : modelData === "tester" ? "info" : "neutral"
                        }
                    }
                }
            }

            ColumnLayout {
                spacing: 8
                Layout.alignment: Qt.AlignVCenter
                KButton {
                    visible: !Api.signedIn
                    kind: "primary"
                    text: "Sign in"
                    Layout.fillWidth: true
                    onClicked: page.openAccount()
                }
                KButton {
                    visible: Api.signedIn
                    text: "Manage account"
                    Layout.fillWidth: true
                    onClicked: page.openAccount()
                }
                KButton {
                    visible: Api.signedIn
                    kind: "ghost"
                    text: "Sign out"
                    Layout.fillWidth: true
                    onClicked: page.openAccount()
                }
            }
        }
    }

    RowGroup {
        visible: Api.signedIn && !!(Api.user && Api.user.profile_url)
        SettingRow {
            clickable: true
            last: true
            title: "Your forum profile"
            description: "Posts, bug reports and badges on klevix.klembyte.com"
            iconName: "internet-web-browser-symbolic"
            onClicked: Desktop.openUrl(Api.user.profile_url)
        }
    }

    SectionLabel { text: "This computer" }

    RowGroup {
        SettingRow {
            title: Desktop.realName
            description: "You (" + Desktop.userName + ")"
            iconName: "im-user-online-symbolic"
        }
        KcmRow {
            module: "kcm_users"
            title: "Users"
            description: "Add people, change passwords and account pictures"
            iconName: "preferences-system-users-symbolic"
            last: true
        }
    }
}
