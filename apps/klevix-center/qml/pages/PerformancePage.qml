// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Performance and task manager (Ctrl+Shift+Esc): live CPU, memory, network
// and disks, the busiest apps with End task, and the power profile.
// Sampling stops when the page is closed.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    property Item shell
    property string profile: ""
    property bool profileAuto: true
    property string filter: ""
    property int confirmPid: -1

    title: "Performance"
    subtitle: stats.cpuName

    SystemStats {
        id: stats
        active: page.visible
        interval: 1000
        processes: true
        historyLength: 60
    }

    // A fixed profile is set as admin (so Klevix remembers it was your
    // choice); Automatic runs as you, and as admin only when a profile was
    // fixed by an admin before.
    Process {
        id: profileProc
        property string error: ""
        onJsonEvent: data => {
            if (data.event === "profile") {
                page.profile = data.profile
                page.profileAuto = !!data.automatic
            } else if (data.event === "error") {
                profileProc.error = data.message
            }
        }
        onFinished: code => {
            const wanted = page.pendingProfile
            page.pendingProfile = ""
            if (!wanted) return
            if (code === 0) {
                if (wanted !== "auto") page.profile = wanted
                page.profileAuto = wanted === "auto"
                Notifier.show("Power profile: " + (wanted === "auto" ? "automatic" : wanted) + ".", "good")
            } else if (wanted === "auto" && !page.profileAdminTried && profileProc.error.indexOf("sudo") >= 0) {
                page.profileAdminTried = true
                page.setProfile("auto", true)
            } else if (code !== 126 && code !== 127) {
                Notifier.show(profileProc.error || "Could not change the power profile.", "bad")
            }
        }
    }
    property string pendingProfile: ""
    property bool profileAdminTried: false
    function setProfile(value, admin) {
        if (profileProc.running) return
        page.pendingProfile = value
        profileProc.error = ""
        const args = ["--json", "profile", value]
        if (admin) profileProc.startAdmin("klevix", args)
        else profileProc.start("klevix", args)
    }
    Component.onCompleted: profileProc.start("klevix", ["--json", "profile"])

    function rate(bytes) { return Desktop.formatBytes(bytes) + "/s" }

    // --- Live tiles ---------------------------------------------------------------------

    GridLayout {
        Layout.fillWidth: true
        columns: page.width > 980 ? 4 : 2
        columnSpacing: 16
        rowSpacing: 16

        StatTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            label: "Processor"
            iconName: "computer-symbolic"
            value: Math.round(stats.cpu) + "%"
            caption: stats.temperature > 0 ? Math.round(stats.temperature) + " °C" : stats.coreCount + " threads"
            Sparkline { width: parent.width; height: 56; values: stats.cpuHistory; capacity: 60 }
        }
        StatTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            label: "Memory"
            iconName: "media-flash-memory-stick-symbolic"
            tone: Theme.info
            value: Desktop.formatBytes(stats.memUsed)
            caption: "of " + Desktop.formatBytes(stats.memTotal) + (stats.swapTotal > 0 ? " · compressed " + Desktop.formatBytes(stats.swapUsed) : "")
            Sparkline { width: parent.width; height: 56; values: stats.memHistory; capacity: 60; tone: Theme.info }
        }
        StatTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            label: "Network"
            iconName: "network-wired-symbolic"
            tone: Theme.good
            value: "↓ " + page.rate(stats.netRx)
            caption: "↑ " + page.rate(stats.netTx)
            Sparkline { width: parent.width; height: 56; values: stats.netHistory; capacity: 60; max: 0; tone: Theme.good }
        }
        StatTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            label: "Up for"
            iconName: "chronometer-symbolic"
            tone: Theme.warning
            value: Desktop.formatDuration(stats.uptime)
            caption: "since the last start"
        }
    }

    // --- Cores and disks --------------------------------------------------------------

    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        Card {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            implicitHeight: coreCol.implicitHeight + 40
            ColumnLayout {
                id: coreCol
                width: parent.width
                spacing: 14
                Text { text: "Processor threads"; color: Theme.text; font.weight: Font.DemiBold; font.pixelSize: Theme.textBody + 1 }
                Flow {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: stats.cores
                        delegate: Item {
                            required property real modelData
                            required property int index
                            width: 30
                            height: 84
                            Rectangle {
                                width: 14
                                height: 64
                                radius: 7
                                color: Theme.surfaceRaised
                                anchors.horizontalCenter: parent.horizontalCenter
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: Math.max(parent.width, parent.height * Math.min(1, modelData / 100))
                                    radius: parent.radius
                                    color: modelData > 90 ? Theme.bad : modelData > 70 ? Theme.warning : Theme.accent
                                    Behavior on height { NumberAnimation { duration: Theme.normal } }
                                }
                            }
                            Text {
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: index + 1
                                color: Theme.textFaint
                                font.pixelSize: 10
                            }
                        }
                    }
                }
            }
        }

        Card {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            implicitHeight: diskCol.implicitHeight + 40
            ColumnLayout {
                id: diskCol
                width: parent.width
                spacing: 12
                Text { text: "Storage"; color: Theme.text; font.weight: Font.DemiBold; font.pixelSize: Theme.textBody + 1 }
                Repeater {
                    model: stats.disks
                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: modelData.name; color: Theme.text; font.pixelSize: Theme.textBody; Layout.fillWidth: true; elide: Text.ElideRight }
                            Text {
                                text: Desktop.formatBytes(modelData.total - modelData.used) + " free of " + Desktop.formatBytes(modelData.total)
                                color: Theme.textMuted
                                font.pixelSize: Theme.textSmall + 1
                            }
                        }
                        Bar { Layout.fillWidth: true; value: modelData.used / modelData.total }
                    }
                }
            }
        }
    }

    // --- Power profile ------------------------------------------------------------------

    Card {
        Layout.fillWidth: true
        implicitHeight: powerRow.implicitHeight + 40
        RowLayout {
            id: powerRow
            width: parent.width
            spacing: 16
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Text { text: "Power profile"; color: Theme.text; font.weight: Font.DemiBold; font.pixelSize: Theme.textBody + 1 }
                Text {
                    text: page.profileAuto ? "Automatic: Gaming while a game runs, Efficient otherwise."
                        : page.profile ? "Fixed to " + page.profile + "." : "Not available on this computer."
                    color: Theme.textMuted
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
            Segmented {
                enabled: page.profile.length > 0 && !profileProc.running
                model: [
                    { value: "auto", label: "Automatic" },
                    { value: "gaming", label: "Gaming" },
                    { value: "efficient", label: "Efficient" },
                    { value: "quiet", label: "Quiet" }
                ]
                value: page.profileAuto ? "auto" : page.profile
                onActivated: value => {
                    page.profileAdminTried = value !== "auto"
                    page.setProfile(value, value !== "auto")
                }
            }
        }
    }

    // --- Task manager -------------------------------------------------------------------

    RowLayout {
        Layout.fillWidth: true
        SectionLabel { text: "Running" }
        KTextField {
            Layout.topMargin: 10
            placeholderText: "Find a process"
            iconName: "search-symbolic"
            implicitWidth: 220
            onTextChanged: page.filter = text.trim().toLowerCase()
        }
    }

    Card {
        Layout.fillWidth: true
        padding: 6
        implicitHeight: procCol.implicitHeight + 12
        ColumnLayout {
            id: procCol
            width: parent.width
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.preferredHeight: 34
                Text { text: "Name"; color: Theme.textFaint; font.pixelSize: Theme.textSmall + 1; Layout.fillWidth: true }
                Text { text: "CPU"; color: Theme.textFaint; font.pixelSize: Theme.textSmall + 1; Layout.preferredWidth: 70; horizontalAlignment: Text.AlignRight }
                Text { text: "Memory"; color: Theme.textFaint; font.pixelSize: Theme.textSmall + 1; Layout.preferredWidth: 90; horizontalAlignment: Text.AlignRight }
                Item { Layout.preferredWidth: 120 }
            }

            Repeater {
                model: stats.processList.filter(p => !page.filter || p.name.toLowerCase().indexOf(page.filter) >= 0).slice(0, 25)
                delegate: Rectangle {
                    id: proc
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 42
                    radius: Theme.radiusSmall
                    color: procMouse.containsMouse ? Theme.surfaceHover : "transparent"
                    MouseArea { id: procMouse; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        Text {
                            text: proc.modelData.name
                            color: Theme.text
                            font.pixelSize: Theme.textBody
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            text: proc.modelData.cpu.toFixed(1) + "%"
                            color: proc.modelData.cpu > 50 ? Theme.warning : Theme.textMuted
                            font.pixelSize: Theme.textBody
                            font.features: { "tnum": 1 }
                            Layout.preferredWidth: 70
                            horizontalAlignment: Text.AlignRight
                        }
                        Text {
                            text: Desktop.formatBytes(proc.modelData.memory)
                            color: Theme.textMuted
                            font.pixelSize: Theme.textBody
                            font.features: { "tnum": 1 }
                            Layout.preferredWidth: 90
                            horizontalAlignment: Text.AlignRight
                        }
                        Item {
                            Layout.preferredWidth: 120
                            implicitHeight: 30
                            KButton {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                // Focusable for the keyboard; quiet until the row is hovered.
                                visible: proc.modelData.own
                                opacity: procMouse.containsMouse || hovered || activeFocus || page.confirmPid === proc.modelData.pid ? 1 : 0.3
                                implicitHeight: 30
                                text: page.confirmPid === proc.modelData.pid ? "End it?" : "End task"
                                kind: page.confirmPid === proc.modelData.pid ? "danger" : "secondary"
                                onClicked: {
                                    if (page.confirmPid !== proc.modelData.pid) {
                                        page.confirmPid = proc.modelData.pid
                                        return
                                    }
                                    page.confirmPid = -1
                                    if (stats.endProcess(proc.modelData.pid))
                                        Notifier.show(proc.modelData.name + " was asked to close.", "good")
                                    else
                                        Notifier.show("Could not end " + proc.modelData.name + ".", "bad")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
