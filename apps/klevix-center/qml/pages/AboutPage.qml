// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// About Klevix: the version as bug reports use it, this PC, a system report
// to paste, and where to get help.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    property Item shell
    property var doctor: ({})
    property string report: ""

    Process {
        id: doctorJson
        onJsonEvent: data => { if (data.event === "doctor") page.doctor = data }
    }
    Process {
        id: doctorText
        onFinished: (code, output) => { if (code === 0) page.report = output.trim() }
    }
    Component.onCompleted: {
        doctorJson.start("klevix", ["--json", "doctor"])
        doctorText.start("klevix", ["doctor"])
    }

    Card {
        Layout.fillWidth: true
        Layout.topMargin: 8
        padding: 36
        implicitHeight: heroCol.implicitHeight + 72
        clip: true

        Glow {
            width: 520
            height: 520
            anchors.horizontalCenter: parent.horizontalCenter
            y: -330
            color: Theme.accent
        }

        ColumnLayout {
            id: heroCol
            width: parent.width
            spacing: 10
            Image {
                Layout.alignment: Qt.AlignHCenter
                source: Theme.dark ? "qrc:/qt/qml/org/klevix/ui/assets/klevix-logo-horizontal-on-dark.svg"
                                   : "qrc:/qt/qml/org/klevix/ui/assets/klevix-logo-horizontal-on-light.svg"
                sourceSize.width: 520
                Layout.preferredWidth: 260
                Layout.preferredHeight: 260 * implicitHeight / Math.max(1, implicitWidth)
                fillMode: Image.PreserveAspectFit
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                text: "Klevix " + Desktop.version + (Desktop.codename ? " " + Desktop.codename : "")
                color: Theme.text
                font.family: Theme.display
                font.pixelSize: Theme.title
                font.weight: Font.DemiBold
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Fast, good-looking and stable. Built on Debian and KDE Plasma."
                color: Theme.textMuted
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 10
                spacing: 10
                KButton {
                    text: "Copy system report"
                    iconName: "edit-copy-symbolic"
                    enabled: page.report.length > 0
                    onClicked: {
                        Desktop.copyText(page.report)
                        Notifier.show("System report copied. Paste it into your bug report.", "good")
                    }
                }
                KButton {
                    text: "Report a bug"
                    kind: "primary"
                    onClicked: Desktop.openUrl("https://klevix.klembyte.com/forum/bugs/new")
                }
            }
        }
    }

    Card {
        Layout.fillWidth: true
        padding: 6
        implicitHeight: specCol.implicitHeight + 12
        ColumnLayout {
            id: specCol
            width: parent.width
            spacing: 0
            Repeater {
                model: {
                    const d = page.doctor
                    const rows = [["Device name", Desktop.hostName]]
                    rows.push(["Processor", d.cpu || "…"])
                    rows.push(["Graphics", d.gpu && d.gpu.length ? d.gpu.join(", ") : "…"])
                    rows.push(["Memory", d.ram_mb ? (d.ram_mb.total / 1024).toFixed(1) + " GB" : "…"])
                    rows.push(["Storage", d.disk_gb ? d.disk_gb.free + " GB free of " + d.disk_gb.total + " GB" : "…"])
                    rows.push(["Kernel", Desktop.kernel])
                    rows.push(["Start-up", d.firmware ? d.firmware + ", Secure Boot " + d.secure_boot : "…"])
                    rows.push(["Lite mode", Desktop.lite ? "On" : "Off"])
                    return rows
                }
                delegate: RowLayout {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredHeight: 46
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    spacing: 16
                    Text {
                        text: modelData[0]
                        color: Theme.textMuted
                        Layout.preferredWidth: 150
                    }
                    Text {
                        text: modelData[1]
                        color: Theme.text
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: page.width > 900 ? 4 : 2
        columnSpacing: 16
        rowSpacing: 16
        Repeater {
            model: [
                { icon: "internet-web-browser-symbolic", title: "Website", url: "https://klevix.klembyte.com" },
                { icon: "help-contents-symbolic", title: "Documentation", url: "https://klevix.klembyte.com/docs" },
                { icon: "system-users-symbolic", title: "Forum", url: "https://klevix.klembyte.com/forum" },
                { icon: "emblem-favorite-symbolic", title: "Support Klevix", url: "https://klevix.klembyte.com/donate" }
            ]
            delegate: Card {
                required property var modelData
                Layout.fillWidth: true
                clickable: true
                padding: 16
                implicitHeight: 60
                Accessible.name: modelData.title
                onClicked: Desktop.openUrl(modelData.url)
                RowLayout {
                    anchors.fill: parent
                    spacing: 12
                    KIcon { name: modelData.icon; size: 20; color: Theme.accent }
                    Text { text: modelData.title; color: Theme.text; font.weight: Font.Medium; Layout.fillWidth: true }
                    KIcon { name: "go-next-symbolic"; size: 14; color: Theme.textFaint }
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.topMargin: 6
        horizontalAlignment: Text.AlignHCenter
        text: "Made by Klembyte. Klevix is free software under the GNU General Public License, version 3 or later."
        color: Theme.textFaint
        font.pixelSize: Theme.textSmall + 1
        wrapMode: Text.WordWrap
    }
}
