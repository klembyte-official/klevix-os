// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Remote desktop (RDP), off by default: `klevix remote-desktop status|on|off`.
// Status runs as the user; on and off run through pkexec (one password
// prompt; the command then sets up the desktop part for this user).
// Reachable from the local network, and from the internet only from the
// addresses listed here. Turning it on again replaces the firewall rules.

import QtQuick
import QtQuick.Layouts
import QtCore
import org.klevix.ui

Page {
    id: page

    title: "Remote desktop"
    subtitle: "Use this computer from another one"
    headerActions: SettingsSearch {}

    property bool known: false
    property bool active: false
    // False when remote desktop was turned on elsewhere (KDE's settings page):
    // then the firewall is still closed for it.
    property bool configured: true
    property bool firewallOn: true
    // Windows' Remote Desktop Connection asks for your password only once
    // this computer knows it (from your next sign-in here: login, unlock).
    property bool windowsReady: true
    // The list and headless choice as last applied, to spot unsaved changes.
    property var appliedAllowed: []
    property bool appliedHeadless: false
    property var allowed: []
    property bool headless: false
    readonly property bool dirty: active && (headless !== appliedHeadless
                                             || JSON.stringify(allowed) !== JSON.stringify(appliedAllowed))
    readonly property bool busy: actionCli.running

    readonly property var lanRanges: ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "fe80::/10", "fc00::/7"]

    Settings {
        id: saved
        category: "remote-desktop"
        property string allowed: "[]"
        property bool headless: false
    }

    Component.onCompleted: {
        try { allowed = JSON.parse(saved.allowed) } catch (e) { allowed = [] }
        headless = saved.headless
        appliedAllowed = allowed.slice()
        appliedHeadless = headless
        statusCli.run(["remote-desktop", "status"])
    }

    function save() {
        saved.allowed = JSON.stringify(allowed)
        saved.headless = headless
    }

    // IPv4 or IPv6 address, optionally with a /prefix.
    function validAddress(text) {
        const parts = text.split("/")
        if (parts.length > 2) return false
        const addr = parts[0]
        const prefix = parts.length === 2 ? parts[1] : null
        if (prefix !== null && !/^\d{1,3}$/.test(prefix)) return false
        const octet = "(25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)"
        const v4 = new RegExp("^" + octet + "(\\." + octet + "){3}$")
        if (v4.test(addr)) return prefix === null || Number(prefix) <= 32
        if (addr.indexOf(":") < 0 || !/^[0-9a-fA-F:.]+$/.test(addr)) return false
        if (prefix !== null && Number(prefix) > 128) return false
        const halves = addr.split("::")
        if (halves.length > 2) return false
        let groups = 0
        for (let h = 0; h < halves.length; h++) {
            if (!halves[h].length) continue
            const pieces = halves[h].split(":")
            for (let i = 0; i < pieces.length; i++) {
                const piece = pieces[i]
                const lastPiece = h === halves.length - 1 && i === pieces.length - 1
                if (lastPiece && piece.indexOf(".") >= 0) {
                    if (!v4.test(piece)) return false
                    groups += 2
                } else if (/^[0-9a-fA-F]{1,4}$/.test(piece)) {
                    groups += 1
                } else {
                    return false
                }
            }
        }
        return halves.length === 2 ? groups < 8 : groups === 8
    }

    function addAddress() {
        const value = addressField.text.trim()
        if (!value.length) return
        if (!validAddress(value)) {
            addressError.text = "“" + value + "” isn't an IP address or range. Try 203.0.113.7, 203.0.113.0/24 or 2001:db8::/48."
            return
        }
        if (allowed.indexOf(value) >= 0) {
            addressError.text = value + " is already in the list."
            return
        }
        allowed = allowed.concat([value])
        addressField.clear()
        addressError.text = ""
        save()
    }

    function removeAddress(value) {
        allowed = allowed.filter(a => a !== value)
        save()
    }

    function enableArgs() {
        let args = ["remote-desktop", "on"]
        for (let i = 0; i < allowed.length; i++) args.push("--allow", allowed[i])
        if (headless) args.push("--headless")
        return args
    }

    property bool reapply: false

    Cli {
        id: statusCli
        quiet: true
        onEvent: data => {
            if (data.event === "remote-desktop") {
                page.active = !!data.active
                page.configured = data.configured !== false
                page.firewallOn = data.firewall !== false
                page.windowsReady = data.windows_ready !== false
                page.known = true
                // Without the rules (they need root), the addresses Klevix opened.
                if (!data.rules_known && data.allowed) {
                    for (const source of data.allowed) {
                        if (page.allowed.indexOf(source) < 0) page.allowed = page.allowed.concat([source])
                    }
                    page.appliedAllowed = page.allowed.slice()
                    page.save()
                }
            } else if (data.event === "rule") {
                // "3389/tcp ALLOW 203.0.113.7 # Remote desktop": keep internet addresses.
                const words = (data.message || "").trim().split(/\s+/)
                let i = words.indexOf("ALLOW")
                if (i < 0) return
                i += 1
                if (words[i] === "IN") i += 1
                const source = words[i]
                if (!source || source === "Anywhere" || page.lanRanges.indexOf(source) >= 0) return
                if (page.allowed.indexOf(source) < 0) {
                    page.allowed = page.allowed.concat([source])
                    page.appliedAllowed = page.allowed.slice()
                    page.save()
                }
            }
        }
    }

    Cli {
        id: actionCli
        onSucceeded: {
            if (page.reapply) {
                page.reapply = false
                actionCli.run(page.enableArgs(), true)
                return
            }
            page.appliedAllowed = page.allowed.slice()
            page.appliedHeadless = page.headless
            statusCli.run(["remote-desktop", "status"])
        }
        onFailed: {
            page.reapply = false
            statusCli.run(["remote-desktop", "status"])
        }
    }

    PageIntro {
        iconName: "network-server-symbolic"
        title: "Reach this computer from anywhere you allow"
        text: "Connect with any Remote Desktop (RDP) app to this computer's address, port 3389. It's reachable from your local network. To connect over the internet, add the IP address you connect from under “Connect from the internet” below."
    }

    Banner {
        Layout.fillWidth: true
        visible: page.known && page.active && page.firewallOn && !page.configured
        tone: "warning"
        title: "The firewall still blocks remote desktop"
        text: "Remote desktop was turned on outside Klevix Settings, so nobody can connect yet. Add the internet addresses you connect from below, then open the firewall."
        actionText: page.busy ? "" : "Open the firewall"
        onAction: actionCli.run(page.enableArgs(), true)
    }

    RowGroup {
        SettingRow {
            title: "Remote desktop"
            description: !page.known ? (statusCli.running ? "Checking…" : "The status isn't available on this system.")
                       : page.active ? "On. Reachable from your local network" + (page.appliedAllowed.length ? " and " + page.appliedAllowed.length + (page.appliedAllowed.length === 1 ? " internet address." : " internet addresses.") : ".")
                       : "Off. Nobody can connect."
            iconName: "network-server-symbolic"
            Spinner { visible: page.busy || statusCli.running; size: 16 }
            Badge {
                visible: page.known && !page.busy
                text: page.active ? "On" : "Off"
                tone: page.active ? "good" : "neutral"
            }
            KSwitch {
                checked: page.active
                enabled: page.known && !page.busy
                Accessible.name: "Remote desktop"
                onToggled: {
                    const wanted = checked
                    checked = Qt.binding(() => page.active)
                    actionCli.run(wanted ? page.enableArgs() : ["remote-desktop", "off"], true)
                }
            }
        }
        SettingRow {
            title: "Headless mode"
            description: "For computers without a screen, such as virtual machines: your desktop starts at boot and locks itself; unlock it over remote desktop with your password."
            iconName: "computer-symbolic"
            last: !page.dirty
            KSwitch {
                checked: page.headless
                enabled: !page.busy
                Accessible.name: "Headless mode"
                onToggled: { page.headless = checked; page.save() }
            }
        }
        SettingRow {
            visible: page.dirty
            last: true
            title: "Apply your changes"
            description: "Remote desktop restarts with the new addresses and options."
            iconName: "view-refresh-symbolic"
            KButton {
                kind: "primary"
                text: "Apply"
                busy: page.busy
                enabled: !page.busy
                onClicked: {
                    page.reapply = false
                    actionCli.run(page.enableArgs(), true)
                }
            }
        }
    }

    SectionLabel { text: "Connect from the internet: allowed addresses" }

    Card {
        Layout.fillWidth: true
        implicitWidth: 320
        implicitHeight: listColumn.implicitHeight + padding * 2
        padding: 4

        ColumnLayout {
            id: listColumn
            width: parent.width
            spacing: 0

            // Empty state
            RowLayout {
                visible: page.allowed.length === 0
                spacing: 14
                Layout.fillWidth: true
                Layout.margins: 16
                KIcon {
                    name: "globe-symbolic"
                    size: 20
                    color: Theme.textFaint
                }
                Text {
                    text: "No internet addresses yet: only computers on your local network can connect. Add your home or office address to connect from there."
                    color: Theme.textMuted
                    font.pixelSize: Theme.textBody
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }

            Repeater {
                model: page.allowed
                delegate: Item {
                    id: entry
                    required property string modelData
                    Layout.fillWidth: true
                    implicitHeight: 52
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 10
                        spacing: 14
                        KIcon {
                            name: "globe-symbolic"
                            size: 20
                            color: Theme.textMuted
                        }
                        Text {
                            text: entry.modelData
                            color: Theme.text
                            font.family: "DejaVu Sans Mono"
                            font.pixelSize: Theme.textBody
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Badge {
                            visible: page.active && page.appliedAllowed.indexOf(entry.modelData) < 0
                            text: "Not applied yet"
                            tone: "warning"
                        }
                        KButton {
                            kind: "ghost"
                            iconName: "edit-delete-symbolic"
                            enabled: !page.busy
                            Accessible.name: "Remove " + entry.modelData
                            onClicked: page.removeAddress(entry.modelData)
                        }
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        height: 1
                        color: Theme.line
                    }
                }
            }

            Rectangle {
                visible: page.allowed.length === 0
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                implicitHeight: 1
                color: Theme.line
            }

            RowLayout {
                spacing: 10
                Layout.fillWidth: true
                Layout.margins: 16
                KTextField {
                    id: addressField
                    placeholderText: "Your home or office IP address, like 203.0.113.7"
                    iconName: "list-add-symbolic"
                    enabled: !page.busy
                    Layout.fillWidth: true
                    Accessible.name: "Internet address to allow"
                    onAccepted: page.addAddress()
                    onTextChanged: addressError.text = ""
                }
                KButton {
                    text: "Add"
                    enabled: !page.busy && addressField.text.trim().length > 0
                    onClicked: page.addAddress()
                }
            }

            Text {
                id: addressError
                visible: text.length > 0
                color: Theme.bad
                font.pixelSize: Theme.textBody - 1
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 14
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text
            }
        }
    }

    SectionLabel { text: "Sign-in" }

    // The Klevix KRdp checks your own user name and password (PAM), inside
    // the encrypted connection: no separate remote desktop password.
    Card {
        Layout.fillWidth: true
        implicitWidth: 320
        implicitHeight: signInRow.implicitHeight + padding * 2
        padding: 16

        RowLayout {
            id: signInRow
            width: parent.width
            spacing: 14
            KIcon {
                name: "system-switch-user-symbolic"
                size: 20
                color: Theme.textMuted
            }
            ColumnLayout {
                spacing: 2
                Layout.fillWidth: true
                Text {
                    text: "Sign in as “" + Desktop.userName + "” with your own password"
                    color: Theme.text
                    font.pixelSize: Theme.textBody
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                Text {
                    text: "The same user name and password you sign in with here. They travel encrypted, and nothing asks for permission on this computer's screen. The first time, your Remote Desktop app asks you to trust this computer's certificate."
                    color: Theme.textMuted
                    font.pixelSize: Theme.textBody - 1
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }
    }

    // Windows' Remote Desktop Connection only asks for a password when this
    // computer can check it the Windows way (NLA), which it learns at your
    // next sign-in here. Until then it connects without one and is turned away.
    Banner {
        Layout.fillWidth: true
        visible: page.known && page.active && !page.windowsReady
        tone: "warning"
        title: "One more step for Windows"
        text: "Lock the screen and unlock it with your password once (or sign out and in). After that, Windows' Remote Desktop Connection asks for your password and signs you in. Other Remote Desktop apps work already."
        actionText: "Lock the screen"
        onAction: locker.start("loginctl", ["lock-session"])
    }

    property Process locker: Process {
        onFinished: statusTimer.restart()
    }

    // Check again after unlocking.
    Timer {
        id: statusTimer
        interval: 4000
        repeat: true
        running: page.known && page.active && !page.windowsReady && page.visible
        onTriggered: if (!statusCli.running && !page.busy) statusCli.run(["remote-desktop", "status"])
    }

    // The server's recent sign-in attempts and errors, for when a connection
    // fails: readable (and selectable) here, no terminal needed.
    SectionLabel { text: "Connection log" }

    property string logText: ""

    Cli {
        id: logCli
        quiet: true
        onEvent: data => { if (data.event === "log") page.logText = data.message || "" }
        onFailed: message => page.logText = message
    }

    Card {
        Layout.fillWidth: true
        implicitWidth: 320
        implicitHeight: logColumn.implicitHeight + padding * 2
        padding: 16

        ColumnLayout {
            id: logColumn
            width: parent.width
            spacing: 12

            RowLayout {
                spacing: 14
                Layout.fillWidth: true
                KIcon {
                    name: "view-list-text-symbolic"
                    size: 20
                    color: Theme.textMuted
                }
                Text {
                    text: "Can't connect? The log shows what the remote desktop server saw: sign-in attempts and errors since this computer started."
                    color: Theme.textMuted
                    font.pixelSize: Theme.textBody - 1
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                KButton {
                    text: page.logText.length ? "Refresh" : "Show connection log"
                    busy: logCli.running
                    enabled: !logCli.running
                    onClicked: logCli.run(["remote-desktop", "log"])
                }
            }

            TextEdit {
                visible: page.logText.length > 0
                text: page.logText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                color: Theme.text
                selectionColor: Theme.accent
                font.family: "DejaVu Sans Mono"
                font.pixelSize: Theme.textBody - 2
                Layout.fillWidth: true
                Accessible.name: "Connection log"
            }
        }
    }
}
