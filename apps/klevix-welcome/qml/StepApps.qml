// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Step 3: popular apps from Flathub. The chosen ones install in the
// background once the user continues.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

FocusScope {
    id: step

    // Re-read the install state when it changes.
    property int revision: 0
    Connections {
        target: Wizard
        function onPendingChanged() { step.revision++ }
        function onFinishedCountChanged() { step.revision++ }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 14
        spacing: 0

        StepHeader {
            title: "Get your favourite apps"
            subtitle: "Choose a few to start with. Thousands more are waiting in the Store in Klevix Center."
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.topMargin: 24
            columns: 3
            rowSpacing: 10
            columnSpacing: 10

            Repeater {
                model: Wizard.catalog
                delegate: AppTile {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    appId: modelData.id
                    name: modelData.name
                    kind: modelData.kind
                    iconUrl: Wizard.iconUrl(modelData.id)
                    checked: Wizard.isSelected(modelData.id)
                    status: step.revision >= 0 ? Wizard.statusOf(modelData.id) : ""
                    onToggled: Wizard.toggle(modelData.id)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 14
            spacing: 8
            KIcon {
                name: "info-symbolic"
                size: 14
                color: Theme.textFaint
            }
            Text {
                text: Wizard.selectedCount === 0 ? "Nothing chosen. You can skip this step."
                    : Wizard.selectedCount === 1 ? "1 app chosen. You can keep going while it installs."
                    : Wizard.selectedCount + " apps chosen. You can keep going while they install."
                color: Theme.textMuted
                font.pixelSize: Theme.textBody - 1
                Layout.fillWidth: true
            }
            KButton {
                visible: Wizard.selectedCount > 0
                kind: "ghost"
                text: "Clear"
                implicitHeight: 30
                onClicked: Wizard.selected = ({})
            }
        }

        Item { Layout.fillHeight: true }
    }
}
