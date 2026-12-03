// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// One app in the store grid: icon, name, summary and its state.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Card {
    id: card

    // { id, name, summary, icon, developer, verified, source, installable }
    property var app: ({})
    readonly property string state: app.builtIn ? "installed"
        : CenterState.busy[app.id] || (CenterState.isInstalled(app.id) ? "installed" : "")

    clickable: true
    padding: 16
    implicitHeight: 112
    Accessible.name: (app.name || "") + ", " + (app.summary || "")

    RowLayout {
        anchors.fill: parent
        spacing: 14

        AppIcon {
            size: 56
            source: card.app.icon || ""
            name: card.app.name || ""
            Layout.alignment: Qt.AlignTop
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 3
            RowLayout {
                spacing: 6
                Layout.fillWidth: true
                Text {
                    text: card.app.name || ""
                    color: Theme.text
                    font.pixelSize: Theme.textLarge
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                KIcon {
                    visible: !!card.app.verified
                    name: "checkmark-symbolic"
                    size: 14
                    color: Theme.good
                }
            }
            Text {
                text: card.app.developer || ""
                visible: text.length > 0
                color: Theme.textFaint
                font.pixelSize: Theme.textSmall
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Text {
                text: card.app.summary || ""
                color: Theme.textMuted
                font.pixelSize: Theme.textBody - 1
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.topMargin: 2
            }
            Item { Layout.fillHeight: true }
            RowLayout {
                spacing: 6
                Badge {
                    visible: card.state === "installed"
                    text: "Installed"
                    tone: "good"
                }
                Badge {
                    visible: !!card.app.builtIn
                    text: "Part of Klevix"
                    tone: "accent"
                }
                Badge {
                    visible: card.state.length > 0 && card.state !== "installed"
                    text: card.state === "queued" ? "Waiting" : card.state === "downloading" ? "Downloading"
                        : card.state === "removing" ? "Removing" : "Installing"
                    tone: "accent"
                }
                Badge {
                    visible: card.app.installable === false
                    text: "Under review"
                    tone: "warning"
                }
            }
        }
    }
}
