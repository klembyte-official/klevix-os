// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Home: how this PC is doing at a glance, quick actions and popular apps.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui
import "Store.js" as Store

Page {
    id: page

    property Item shell
    property var doctor: ({})
    property int snapshotCount: -1
    property var popular: []

    readonly property string firstName: Desktop.realName.split(" ")[0]
    readonly property string greeting: {
        const h = new Date().getHours()
        return h < 6 ? "Good night" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening"
    }
    readonly property var systemDisk: {
        const d = stats.disks
        for (let i = 0; i < d.length; i++) if (d[i].mount === "/") return d[i]
        return d.length ? d[0] : null
    }
    readonly property int updates: Math.max(0, CenterState.updatesPending) + CenterState.flatpakUpdates

    title: greeting + (firstName.length ? ", " + firstName : "")
    subtitle: page.updates > 0 ? "Updates are ready for your PC." : "Your PC is in good shape."

    SystemStats { id: stats; active: page.visible; interval: 2000; historyLength: 30 }

    Process {
        id: doctorProc
        onJsonEvent: data => { if (data.event === "doctor") page.doctor = data }
    }
    Process {
        id: snapProc
        property int count: 0
        onJsonEvent: data => { if (data.event === "snapshot") count++ }
        onFinished: code => page.snapshotCount = code === 0 ? count : -1
    }

    Component.onCompleted: {
        doctorProc.start("klevix", ["--json", "doctor"])
        snapProc.start("klevix", ["--json", "rollback"])
        Api.get(Store.FLATHUB + "/collection/popular?page=1&per_page=12", (ok, status, data) => {
            if (!page) return // the page was closed meanwhile
            if (ok && data && data.hits)
                page.popular = data.hits.slice(0, 6).map(Store.fromFlathub)
        })
    }

    // --- Device and updates -------------------------------------------------------

    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        Card {
            Layout.fillWidth: true
            Layout.preferredWidth: 3
            Layout.fillHeight: true
            implicitHeight: 176
            padding: 24
            clip: true

            Glow {
                width: 320
                height: 320
                x: parent.width - 170
                y: -120
                color: Theme.accent
            }

            RowLayout {
                anchors.fill: parent
                spacing: 22
                Image {
                    source: Theme.dark ? "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark.svg"
                                       : "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark-ember.svg"
                    sourceSize: Qt.size(160, 160)
                    Layout.preferredWidth: 72
                    Layout.preferredHeight: 72
                    fillMode: Image.PreserveAspectFit
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: Desktop.hostName
                        color: Theme.text
                        font.family: Theme.display
                        font.pixelSize: Theme.title
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "Klevix " + Desktop.version + (Desktop.codename ? " · " + Desktop.codename : "")
                        color: Theme.textMuted
                        font.pixelSize: Theme.textBody
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    Item { implicitHeight: 8 }
                    GridLayout {
                        columns: 2
                        columnSpacing: 14
                        rowSpacing: 3
                        Layout.fillWidth: true
                        Repeater {
                            model: [
                                ["Processor", stats.cpuName.replace(/\(R\)|\(TM\)|CPU /g, "").replace(/\s+/g, " ")],
                                ["Graphics", page.doctor.gpu && page.doctor.gpu.length ? page.doctor.gpu[0] : "…"],
                                ["Memory", stats.memTotal > 0 ? Desktop.formatBytes(stats.memTotal) : "…"],
                                ["Up for", stats.uptime > 0 ? Desktop.formatDuration(stats.uptime) : "…"]
                            ]
                            delegate: Text {
                                required property var modelData
                                required property int index
                                Layout.row: index
                                Layout.column: 0
                                text: modelData[0]
                                color: Theme.textFaint
                                font.pixelSize: Theme.textSmall + 1
                            }
                        }
                        Repeater {
                            model: [
                                stats.cpuName.replace(/\(R\)|\(TM\)|CPU /g, "").replace(/\s+/g, " "),
                                page.doctor.gpu && page.doctor.gpu.length ? page.doctor.gpu[0] : "…",
                                stats.memTotal > 0 ? Desktop.formatBytes(stats.memTotal) : "…",
                                stats.uptime > 0 ? Desktop.formatDuration(stats.uptime) : "…"
                            ]
                            delegate: Text {
                                required property string modelData
                                required property int index
                                Layout.row: index
                                Layout.column: 1
                                Layout.fillWidth: true
                                text: modelData
                                color: Theme.text
                                font.pixelSize: Theme.textSmall + 1
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }

        Card {
            Layout.fillWidth: true
            Layout.preferredWidth: 2
            Layout.fillHeight: true
            implicitHeight: 176
            padding: 24
            highlighted: page.updates > 0

            ColumnLayout {
                anchors.fill: parent
                spacing: 6
                Rectangle {
                    width: 40
                    height: 40
                    radius: 12
                    color: Theme.wash(page.updates > 0 ? Theme.accent : Theme.good, 0.16)
                    KIcon {
                        anchors.centerIn: parent
                        name: page.updates > 0 ? "system-software-update-symbolic" : "emblem-ok-symbolic"
                        size: 20
                        color: page.updates > 0 ? Theme.accent : Theme.good
                    }
                }
                Text {
                    text: CenterState.updatesPending < 0 && CenterState.flatpakUpdates === 0 ? "Updates"
                        : page.updates > 0 ? page.updates + (page.updates === 1 ? " update" : " updates") + " ready"
                        : "You're up to date"
                    color: Theme.text
                    font.family: Theme.display
                    font.pixelSize: Theme.titleSmall + 1
                    font.weight: Font.DemiBold
                    Layout.topMargin: 6
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                Text {
                    text: CenterState.restartNeeded ? "Restart when it suits you to finish the last update."
                        : "A snapshot is taken before every update."
                    color: Theme.textMuted
                    font.pixelSize: Theme.textBody - 1
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                Item { Layout.fillHeight: true }
                KButton {
                    text: page.updates > 0 ? "Install updates" : "Open updates"
                    kind: page.updates > 0 ? "primary" : "secondary"
                    onClicked: page.shell.go("updates")
                }
            }
        }
    }

    // --- Live status ------------------------------------------------------------------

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
            caption: stats.coreCount + " threads"
            Sparkline { width: parent.width; height: 40; values: stats.cpuHistory; capacity: 30 }
        }
        StatTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            label: "Memory"
            iconName: "media-flash-memory-stick-symbolic"
            tone: Theme.info
            value: Desktop.formatBytes(stats.memUsed)
            caption: "of " + Desktop.formatBytes(stats.memTotal) + " in use"
            Sparkline { width: parent.width; height: 40; values: stats.memHistory; capacity: 30; tone: Theme.info }
        }
        StatTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            label: "Storage"
            iconName: "drive-harddisk-symbolic"
            tone: Theme.good
            value: page.systemDisk ? Desktop.formatBytes(page.systemDisk.total - page.systemDisk.used) + " free" : "…"
            caption: page.systemDisk ? "of " + Desktop.formatBytes(page.systemDisk.total) : ""
            Bar {
                width: parent.width
                value: page.systemDisk ? page.systemDisk.used / page.systemDisk.total : 0
                Layout.topMargin: 16
            }
        }
        StatTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            label: "Snapshots"
            iconName: "document-revert-symbolic"
            tone: Theme.warning
            value: page.snapshotCount < 0 ? "…" : String(page.snapshotCount)
            caption: page.snapshotCount > 0 ? "Roll back from Snapshots or the boot menu" : "Taken before every update"
        }
    }

    // --- Quick actions --------------------------------------------------------------

    SectionLabel { text: "Quick actions" }

    GridLayout {
        Layout.fillWidth: true
        columns: page.width > 980 ? 4 : 2
        columnSpacing: 16
        rowSpacing: 16
        Repeater {
            model: [
                { icon: "package-symbolic", title: "Get apps", text: "Klevix store and Flathub", page: "store" },
                { icon: "speedometer-symbolic", title: "Task manager", text: "What is using your PC", page: "performance" },
                { icon: "configure-symbolic", title: "Settings", text: "Look, network, privacy", run: "klevix-settings" },
                { icon: "help-contents-symbolic", title: "Get help", text: "Docs and the Klevix forum", url: "https://klevix.klembyte.com/docs" }
            ]
            delegate: Card {
                required property var modelData
                Layout.fillWidth: true
                clickable: true
                padding: 16
                implicitHeight: 76
                Accessible.name: modelData.title
                onClicked: {
                    if (modelData.page) page.shell.go(modelData.page)
                    else if (modelData.run) Desktop.startDetached(modelData.run, [])
                    else Desktop.openUrl(modelData.url)
                }
                RowLayout {
                    anchors.fill: parent
                    spacing: 14
                    Rectangle {
                        width: 40
                        height: 40
                        radius: 12
                        color: Theme.accentSoft
                        KIcon { anchors.centerIn: parent; name: modelData.icon; size: 20; color: Theme.accent }
                    }
                    ColumnLayout {
                        spacing: 1
                        Layout.fillWidth: true
                        Text {
                            text: modelData.title
                            color: Theme.text
                            font.weight: Font.DemiBold
                            font.pixelSize: Theme.textBody + 1
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                        Text {
                            text: modelData.text
                            color: Theme.textMuted
                            font.pixelSize: Theme.textSmall + 1
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }

    // --- Popular apps -------------------------------------------------------------

    RowLayout {
        Layout.fillWidth: true
        visible: page.popular.length > 0
        SectionLabel { text: "Popular apps" }
        KButton {
            text: "See all"
            kind: "ghost"
            Layout.topMargin: 10
            onClicked: page.shell.go("store")
        }
    }

    GridLayout {
        Layout.fillWidth: true
        visible: page.popular.length > 0
        columns: page.width > 980 ? 3 : 2
        columnSpacing: 16
        rowSpacing: 16
        Repeater {
            model: page.popular
            delegate: AppCard {
                required property var modelData
                Layout.fillWidth: true
                app: modelData
                onClicked: {
                    CenterState.openApp = modelData
                    page.shell.go("store")
                }
            }
        }
    }

    Item { implicitHeight: 8 }
}
