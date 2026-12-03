// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Network & internet: connections (KDE's pages) and the firewall, read with
// `klevix firewall` and changed with `klevix firewall --ssh` (administrator).

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    title: "Network & internet"
    subtitle: "Wi-Fi, Ethernet, VPN and the firewall"
    headerActions: SettingsSearch {}

    property bool known: false
    property bool active: false
    property bool ssh: false

    Cli {
        id: statusCli
        quiet: true
        onEvent: data => {
            if (data.event !== "firewall") return
            page.active = !!data.active
            page.ssh = !!data.ssh
            page.known = true
        }
    }
    Cli {
        id: sshCli
        onSucceeded: statusCli.run(["firewall"])
    }
    Component.onCompleted: statusCli.run(["firewall"])

    PageIntro {
        iconName: "network-wireless-symbolic"
        title: "Connections"
        text: "Join a Wi-Fi network, set up a wired connection or add a VPN. The network icon in the panel shows networks nearby."
        actionText: "Open network settings"
        onAction: Desktop.openSettings("kcm_networkmanagement")
    }

    RowGroup {
        KcmRow {
            module: "kcm_networkmanagement"
            title: "Wi-Fi and Ethernet"
            description: "Saved networks, passwords and connection details"
            iconName: "network-wired-symbolic"
        }
        KcmRow {
            module: "kcm_networkmanagement"
            title: "VPN"
            description: "Add WireGuard, OpenVPN and other VPN connections"
            iconName: "network-vpn-symbolic"
        }
        KcmRow {
            module: "kcm_proxy"
            title: "Proxy"
            description: "Only needed on some work or school networks"
            iconName: "globe-symbolic"
        }
        SettingRow {
            clickable: true
            title: "Remote desktop"
            description: "Use this computer from another one"
            iconName: "network-server-symbolic"
            last: true
            onClicked: Router.open("remote")
        }
    }

    SectionLabel { text: "Firewall" }

    RowGroup {
        SettingRow {
            title: "Firewall"
            description: !page.known ? (statusCli.running ? "Checking the firewall…" : "The firewall status isn't available on this system.")
                       : page.active ? "On. Connections from outside that you didn't ask for are blocked."
                       : "Off. Turn it on with the klevix system tool to block unwanted connections."
            iconName: "security-high-symbolic"
            Spinner { visible: statusCli.running; size: 16 }
            Badge {
                visible: !statusCli.running
                text: !page.known ? "Unknown" : page.active ? "Active" : "Off"
                tone: !page.known ? "neutral" : page.active ? "good" : "warning"
            }
        }
        SettingRow {
            last: true
            title: "Remote sign-in (SSH)"
            description: "Lets you open a terminal on this computer from another one. Only from your local network, with keys only."
            iconName: "network-connect-symbolic"
            Spinner { visible: sshCli.running; size: 16 }
            KSwitch {
                checked: page.ssh
                enabled: page.known && !sshCli.running
                Accessible.name: "Remote sign-in (SSH)"
                onToggled: {
                    const wanted = checked
                    checked = Qt.binding(() => page.ssh)
                    sshCli.run(["firewall", "--ssh", wanted ? "on" : "off"], true)
                }
            }
        }
    }
}
