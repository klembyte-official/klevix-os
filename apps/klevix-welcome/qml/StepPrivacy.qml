// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Step 4: usage statistics and crash reports. Both are off unless the user
// turns them on here; each says exactly what would be sent.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

FocusScope {
    id: step

    component Choice: Card {
        id: choice

        property string title: ""
        property string summary: ""
        property string iconName: ""
        property bool checked: false
        property var sent: []
        property string footnote: ""
        signal toggled(bool on)

        Layout.fillWidth: true
        implicitHeight: body.implicitHeight + padding * 2
        padding: 18
        border.color: checked ? Theme.accentLine : Theme.line
        Accessible.role: Accessible.Grouping
        Accessible.name: title

        ColumnLayout {
            id: body
            width: parent.width
            spacing: 0

            RowLayout {
                spacing: 14
                Layout.fillWidth: true
                Rectangle {
                    width: 36
                    height: 36
                    radius: 10
                    color: Theme.wash(Theme.accent, choice.checked ? 0.18 : 0.10)
                    KIcon {
                        anchors.centerIn: parent
                        name: choice.iconName
                        size: 18
                        color: Theme.accent
                    }
                }
                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true
                    Text {
                        text: choice.title
                        color: Theme.text
                        font.pixelSize: Theme.textLarge
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }
                    Text {
                        text: choice.summary
                        color: Theme.textMuted
                        font.pixelSize: Theme.textBody
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
                KSwitch {
                    checked: choice.checked
                    text: choice.title
                    Accessible.description: choice.summary
                    onToggled: {
                        choice.toggled(checked)
                        checked = Qt.binding(() => choice.checked)
                    }
                    Layout.leftMargin: 8
                }
            }

            Text {
                text: "What is sent"
                color: Theme.textFaint
                font.pixelSize: Theme.textSmall
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                font.capitalization: Font.AllUppercase
                Layout.topMargin: 14
                Layout.leftMargin: 50
            }

            GridLayout {
                columns: 2
                rowSpacing: 5
                columnSpacing: 20
                Layout.fillWidth: true
                Layout.topMargin: 7
                Layout.leftMargin: 50
                Repeater {
                    model: choice.sent
                    delegate: Bullet {
                        required property string modelData
                        text: modelData
                        Layout.preferredWidth: 1
                    }
                }
            }

            Text {
                text: choice.footnote
                color: Theme.textMuted
                font.pixelSize: Theme.textBody - 1
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                Layout.topMargin: 10
                Layout.leftMargin: 50
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 14
        spacing: 0

        StepHeader {
            title: "Your privacy, your call"
            subtitle: "Klevix sends nothing unless you allow it. Both of these are off until you turn them on."
        }

        Choice {
            Layout.topMargin: 22
            title: "Share usage statistics"
            summary: "Helps us see which hardware to test on and where Klevix is slow."
            iconName: "view-statistics-symbolic"
            checked: Wizard.telemetry
            sent: ["Klevix version", "Hardware summary (CPU, graphics, memory)", "How long start-up takes",
                   "Memory in use", "Your language", "Whether lite mode is on"]
            footnote: "Once a day, with a random ID that is not linked to you. Turning it off deletes the ID."
            onToggled: on => Wizard.setTelemetry(on)
        }

        Choice {
            Layout.topMargin: 12
            title: "Send crash reports"
            summary: "When a Klevix app or service crashes, tell us so we can fix it."
            iconName: "tools-report-bug-symbolic"
            checked: Wizard.crashReports
            sent: ["Which Klevix component crashed", "Where in its code it happened"]
            footnote: "Paths in your home folder, user names, IP addresses and host names are removed before anything is sent."
            onToggled: on => Wizard.setCrashReports(on)
        }

        RowLayout {
            Layout.topMargin: 14
            spacing: 6
            KIcon {
                name: "security-high-symbolic"
                size: 14
                color: Theme.textFaint
            }
            Text {
                text: "You can change both any time in Settings."
                color: Theme.textMuted
                font.pixelSize: Theme.textBody - 1
            }
            Text {
                id: link
                text: "Read the privacy policy"
                color: Theme.accent
                font.pixelSize: Theme.textBody - 1
                font.weight: Font.DemiBold
                font.underline: linkMouse.containsMouse || activeFocus
                activeFocusOnTab: true
                Layout.leftMargin: 4
                Accessible.role: Accessible.Link
                Accessible.name: text
                Keys.onSpacePressed: Desktop.openUrl("https://klevix.klembyte.com/privacy")
                Keys.onReturnPressed: Desktop.openUrl("https://klevix.klembyte.com/privacy")
                MouseArea {
                    id: linkMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Desktop.openUrl("https://klevix.klembyte.com/privacy")
                }
            }
        }

        Item { Layout.fillHeight: true }
    }
}
