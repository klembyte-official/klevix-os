// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The apps chosen in the Apps step and how their installs are going, with a
// gentle note and Try again for any that did not work.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Card {
    id: list

    padding: 16
    implicitHeight: body.implicitHeight + padding * 2
    Accessible.role: Accessible.Grouping
    Accessible.name: "App installs"

    readonly property int total: Wizard.pending + Wizard.finishedCount
    property int failed: 0
    property string failure: ""

    function countFailed() {
        let n = 0
        let first = ""
        for (let i = 0; i < Wizard.installs.count; i++) {
            const row = Wizard.installs.get(i)
            if (row.status === "failed") {
                n++
                if (!first.length) first = row.message
            }
        }
        failed = n
        failure = first
    }
    Connections {
        target: Wizard
        function onPendingChanged() { list.countFailed() }
        function onFinishedCountChanged() { list.countFailed() }
    }
    Component.onCompleted: countFailed()

    ColumnLayout {
        id: body
        width: parent.width
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: Wizard.pending > 0 ? "Installing your apps"
                    : list.failed > 0 ? "Some apps could not be installed" : "Your apps are ready"
                color: Theme.text
                font.pixelSize: Theme.textBody + 1
                font.weight: Font.DemiBold
                Accessible.role: Accessible.Heading
                Accessible.name: text
            }
            Text {
                text: (Wizard.finishedCount - list.failed) + " of " + list.total
                color: Theme.textMuted
                font.pixelSize: Theme.textBody - 1
                font.features: { "tnum": 1 }
                Layout.fillWidth: true
            }
            Text {
                visible: Wizard.pending > 0
                text: "You can start using Klevix meanwhile"
                color: Theme.textFaint
                font.pixelSize: Theme.textBody - 1
            }
        }

        Bar {
            Layout.fillWidth: true
            value: list.total > 0 ? (Wizard.finishedCount - list.failed) / list.total : 0
            tone: Theme.accent
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 3
            rowSpacing: 8
            columnSpacing: 16

            Repeater {
                model: Wizard.installs
                delegate: RowLayout {
                    id: row
                    required property int index
                    required property string appId
                    required property string name
                    required property string status
                    required property real progress
                    required property string message
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 9
                    Accessible.role: Accessible.StaticText
                    Accessible.name: name + ": " + (status === "done" ? "installed" : status === "failed" ? message : status)

                    AppIcon {
                        size: 24
                        source: Wizard.iconUrl(row.appId)
                        name: row.name
                    }
                    Text {
                        text: row.name
                        color: Theme.text
                        font.pixelSize: Theme.textBody
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Spinner {
                        visible: row.status === "installing"
                        size: 14
                    }
                    Text {
                        visible: row.status === "installing" && row.progress >= 0
                        text: Math.round(row.progress * 100) + "%"
                        color: Theme.textMuted
                        font.pixelSize: Theme.textSmall
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        visible: row.status === "queued"
                        text: "Waiting"
                        color: Theme.textFaint
                        font.pixelSize: Theme.textSmall
                    }
                    KIcon {
                        visible: row.status === "done"
                        name: "object-select-symbolic"
                        size: 14
                        color: Theme.good
                    }
                    Text {
                        visible: row.status === "failed"
                        text: "Try again"
                        color: Theme.accent
                        font.pixelSize: Theme.textSmall
                        font.weight: Font.DemiBold
                        font.underline: retryMouse.containsMouse || activeFocus
                        activeFocusOnTab: visible
                        Accessible.role: Accessible.Button
                        Accessible.name: "Try installing " + row.name + " again"
                        Keys.onSpacePressed: Wizard.retry(row.index)
                        MouseArea {
                            id: retryMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Wizard.retry(row.index)
                        }
                    }
                }
            }
        }

        Text {
            visible: list.failed > 0 && Wizard.pending === 0 && list.failure.length > 0
            text: list.failure
            color: Theme.textMuted
            font.pixelSize: Theme.textBody - 1
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }
}
