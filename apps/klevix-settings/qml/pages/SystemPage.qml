// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// System: the home page. This device, its update status, and a way into
// the settings people change most.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    title: "System"
    subtitle: "This computer and the settings you change most"
    headerActions: SettingsSearch {}

    Component.onCompleted: Router.refreshUpdates()

    // The device card.
    Card {
        id: device
        Layout.fillWidth: true
        implicitWidth: 320
        implicitHeight: deviceRow.implicitHeight + padding * 2
        padding: 28
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.tint(Theme.surface, Theme.wash(Theme.accent, Theme.dark ? 0.14 : 0.08)) }
            GradientStop { position: 0.7; color: Theme.surface }
        }
        Accessible.name: "This computer: " + Desktop.hostName + ", " + Desktop.prettyName

        RowLayout {
            id: deviceRow
            width: parent.width
            spacing: 24

            Image {
                source: "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark.svg"
                sourceSize: Qt.size(160, 160)
                fillMode: Image.PreserveAspectFit
                Layout.preferredWidth: 76
                Layout.preferredHeight: 76
                Accessible.ignored: true
            }

            ColumnLayout {
                spacing: 4
                Layout.fillWidth: true
                Text {
                    text: Desktop.hostName.length ? Desktop.hostName : "This computer"
                    color: Theme.text
                    font.family: Theme.display
                    font.pixelSize: 26
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Text {
                    text: Desktop.prettyName
                    color: Theme.textMuted
                    font.pixelSize: Theme.textLarge
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Flow {
                    spacing: 8
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    Badge {
                        text: Desktop.realName
                        tone: "neutral"
                        visible: Desktop.realName.length > 0
                    }
                    Badge {
                        text: (Theme.dark ? "Dark" : "Light") + " · " + Router.accentName(Theme.accent)
                        tone: "accent"
                    }
                    Badge {
                        visible: Theme.lite
                        text: "Lite mode"
                        tone: "info"
                    }
                }
            }

            KButton {
                text: "About this computer"
                iconName: "help-about-symbolic"
                Layout.alignment: Qt.AlignVCenter
                onClicked: Router.open("about")
            }
        }
    }

    Banner {
        visible: Router.restartNeeded
        Layout.fillWidth: true
        tone: "info"
        title: "Restart when it suits you"
        text: "Updates were installed that take effect after a restart. Klevix never restarts on its own."
    }

    SectionLabel { text: "Quick settings" }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 12
        rowSpacing: 12

        QuickTile {
            iconName: "system-software-update-symbolic"
            title: "Updates"
            caption: Router.updatesSummary
            target: "updates"
            attention: Router.pendingUpdates > 0
        }
        QuickTile {
            iconName: "draw-brush-symbolic"
            title: "Appearance"
            caption: (Theme.dark ? "Dark" : "Light") + " mode, " + Router.accentName(Theme.accent)
            target: "appearance"
        }
        QuickTile {
            iconName: "monitor-symbolic"
            title: "Display"
            caption: "Resolution, scale, night light"
            target: "display"
        }
        QuickTile {
            iconName: "network-wireless-symbolic"
            title: "Network & internet"
            caption: "Wi-Fi, Ethernet, firewall"
            target: "network"
        }
        QuickTile {
            iconName: "audio-volume-high-symbolic"
            title: "Sound"
            caption: "Speakers, microphone"
            target: "sound"
        }
        QuickTile {
            iconName: "preferences-system-bluetooth-symbolic"
            title: "Bluetooth"
            caption: "Pair headphones, mice, controllers"
            target: "bluetooth"
        }
        QuickTile {
            iconName: "battery-profile-balanced-symbolic"
            title: "Power"
            caption: "Gaming, efficient or quiet"
            target: "power"
        }
        QuickTile {
            iconName: "view-private-symbolic"
            title: "Privacy"
            caption: "Private by default"
            target: "privacy"
        }
        QuickTile {
            iconName: "view-app-grid-symbolic"
            title: "Apps"
            caption: "Default apps, startup apps, get apps"
            target: "apps"
        }
        QuickTile {
            iconName: "user-symbolic"
            title: "Accounts"
            caption: Api.signedIn && Api.user.username ? "Signed in as " + Api.user.username : "Your Klevix account, users"
            target: "accounts"
        }
    }
}
