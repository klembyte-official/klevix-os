// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// About: the Klevix version, this computer's specifications (from
// `klevix doctor`), the system report for bug reports, and links.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    title: "About"
    subtitle: "Klevix and this computer"
    headerActions: SettingsSearch {}

    property var report: null
    readonly property string versionText: ["Klevix", Desktop.version, Desktop.codename].filter(s => s && s.length).join(" ")
    readonly property string missing: doctorCli.running ? "Reading…" : "Not available"

    Cli {
        id: doctorCli
        quiet: true
        onEvent: data => { if (data.event === "doctor") page.report = data }
    }
    Component.onCompleted: doctorCli.run(["doctor"])

    function gb(mb) { return (mb / 1024).toFixed(mb >= 10240 ? 0 : 1) + " GB" }

    // The plain `klevix doctor` text, for bug reports.
    Process {
        id: reportProcess
        onFinished: (code, output, errors) => {
            if (code === 0 && output.trim().length) {
                Desktop.copyText(output.trim())
                Notifier.show("System report copied. Paste it into your bug report.", "good")
            } else {
                Desktop.copyText(page.fallbackReport())
                Notifier.show("Copied a short report. The full one needs the klevix system tool.", "warning")
            }
        }
    }

    function copyReport() {
        if (!Desktop.hasProgram("klevix") || !reportProcess.start("klevix", ["doctor"])) {
            Desktop.copyText(fallbackReport())
            Notifier.show("Copied a short report. The full one needs the klevix system tool.", "warning")
        }
    }

    function fallbackReport() {
        return "Klevix:       " + Desktop.version + "\nKernel:       " + Desktop.kernel
    }

    // Logo and version.
    Card {
        Layout.fillWidth: true
        implicitWidth: 320
        implicitHeight: heroRow.implicitHeight + padding * 2
        padding: 28
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.tint(Theme.surface, Theme.wash(Theme.accent, Theme.dark ? 0.12 : 0.07)) }
            GradientStop { position: 0.7; color: Theme.surface }
        }
        Accessible.name: page.versionText

        RowLayout {
            id: heroRow
            width: parent.width
            spacing: 24

            ColumnLayout {
                spacing: 6
                Layout.fillWidth: true
                Image {
                    source: Theme.dark ? "qrc:/qt/qml/org/klevix/ui/assets/klevix-logo-horizontal-on-dark.svg"
                                       : "qrc:/qt/qml/org/klevix/ui/assets/klevix-logo-horizontal-on-light.svg"
                    sourceSize.height: 96
                    fillMode: Image.PreserveAspectFit
                    Layout.preferredHeight: 44
                    Layout.preferredWidth: 44 * (implicitWidth / Math.max(1, implicitHeight))
                    Layout.bottomMargin: 10
                    Accessible.name: "Klevix"
                }
                Text {
                    text: page.versionText
                    color: Theme.text
                    font.family: Theme.display
                    font.pixelSize: Theme.title
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Text {
                    text: Desktop.prettyName
                    visible: Desktop.prettyName !== page.versionText
                    color: Theme.textMuted
                    font.pixelSize: Theme.textBody
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            KButton {
                kind: "primary"
                text: "Copy system report"
                iconName: "edit-copy-symbolic"
                busy: reportProcess.running
                enabled: !reportProcess.running
                Layout.alignment: Qt.AlignVCenter
                Accessible.description: "Copies a short report without personal details, for bug reports"
                onClicked: page.copyReport()
            }
        }
    }

    SectionLabel { text: "This computer" }

    Card {
        Layout.fillWidth: true
        implicitWidth: 320
        implicitHeight: specs.implicitHeight + padding * 2
        padding: 4

        ColumnLayout {
            id: specs
            width: parent.width
            spacing: 0

            SpecRow { label: "Device name"; value: Desktop.hostName }
            SpecRow {
                label: "Processor"
                placeholder: !page.report
                value: page.report ? page.report.cpu : page.missing
            }
            SpecRow {
                label: "Graphics"
                placeholder: !page.report
                value: page.report && page.report.gpu ? page.report.gpu.join("\n") : page.missing
            }
            SpecRow {
                label: "Memory"
                placeholder: !page.report
                value: page.report && page.report.ram_mb
                       ? page.gb(page.report.ram_mb.total) + " (" + page.gb(page.report.ram_mb.used) + " in use)"
                       : page.missing
            }
            SpecRow {
                label: "Storage"
                placeholder: !page.report
                value: page.report && page.report.disk_gb
                       ? page.report.disk_gb.free + " GB free of " + page.report.disk_gb.total + " GB"
                       : page.missing
            }
            SpecRow { label: "Kernel"; value: page.report ? page.report.kernel : Desktop.kernel }
            SpecRow {
                label: "Firmware"
                placeholder: !page.report
                value: page.report ? page.report.firmware + ", Secure Boot " + page.report.secure_boot : page.missing
            }
            SpecRow {
                label: "Session"
                placeholder: !page.report
                value: page.report ? (page.report.session === "wayland" ? "Wayland" : page.report.session)
                                     + (page.report.lite_mode ? ", lite mode" : "")
                                   : page.missing
            }
            SpecRow {
                last: true
                label: "Snapshots"
                placeholder: !page.report
                value: page.report ? String(page.report.snapshots) : page.missing
            }
        }
    }

    SectionLabel { text: "Help and community" }

    RowGroup {
        SettingRow {
            clickable: true
            title: "Klevix website"
            description: "klevix.klembyte.com"
            iconName: "internet-web-browser-symbolic"
            onClicked: Desktop.openUrl("https://klevix.klembyte.com")
        }
        SettingRow {
            clickable: true
            title: "Documentation"
            description: "Guides and answers to common questions"
            iconName: "documentation-symbolic"
            onClicked: Desktop.openUrl("https://klevix.klembyte.com/docs")
        }
        SettingRow {
            clickable: true
            title: "Forum"
            description: "Ask for help and share ideas"
            iconName: "help-contents-symbolic"
            onClicked: Desktop.openUrl("https://klevix.klembyte.com/forum")
        }
        SettingRow {
            clickable: true
            last: true
            title: "Report a bug"
            description: "Copy the system report first and paste it in"
            iconName: "tools-report-bug-symbolic"
            onClicked: Desktop.openUrl("https://klevix.klembyte.com/forum/bugs/new")
        }
    }

    SectionLabel { text: "Advanced" }

    RowGroup {
        SettingRow {
            clickable: true
            title: "Expert settings"
            description: "Every option of the KDE Plasma desktop, in System Settings"
            iconName: "configure-symbolic"
            onClicked: {
                if (!Desktop.launch("systemsettings"))
                    Notifier.show("Could not open System Settings.", "bad")
            }
        }
        SettingRow {
            clickable: true
            last: true
            title: "Licence"
            description: "Klevix is free software under the GNU General Public License 3.0 or later"
            iconName: "license-symbolic"
            onClicked: Desktop.openUrl("https://www.gnu.org/licenses/gpl-3.0.html")
        }
    }

    Text {
        text: "Made by Klembyte"
        color: Theme.textFaint
        font.pixelSize: Theme.textBody - 1
        horizontalAlignment: Text.AlignHCenter
        Layout.fillWidth: true
        Layout.topMargin: 8
    }
}
