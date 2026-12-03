// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Updates: Klevix and app updates together, always after a snapshot, never
// with a forced restart. Runs `klevix update` (one password prompt) and
// shows its steps live.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    property Item shell
    // The run itself lives in CenterState, so it survives leaving this page.
    readonly property string phase: CenterState.updatePhase
    readonly property var steps: CenterState.updateSteps
    readonly property string resultText: CenterState.updateResult
    readonly property bool restart: CenterState.restartNeeded || CenterState.updateRestart
    readonly property int total: Math.max(0, CenterState.updatesPending) + CenterState.flatpakUpdates

    title: "Updates"
    subtitle: "Klevix, its apps and drivers, kept current and safe."

    function checkedText() {
        if (!CenterState.updatesChecked) return "Not checked yet"
        const d = new Date(CenterState.updatesChecked)
        if (isNaN(d.getTime())) return "Last checked " + CenterState.updatesChecked
        return "Last checked " + d.toLocaleString(Qt.locale(), Locale.ShortFormat)
    }

    // --- Status -------------------------------------------------------------------------

    Card {
        Layout.fillWidth: true
        padding: 28
        implicitHeight: statusRow.implicitHeight + 56
        highlighted: page.total > 0 && page.phase === "idle"
        clip: true

        Glow {
            width: 420
            height: 420
            x: parent.width - 260
            y: -220
            color: page.phase === "failed" ? Theme.bad : page.total > 0 || page.phase === "updating" || CenterState.updatesPending < 0 ? Theme.accent : Theme.good
        }

        RowLayout {
            id: statusRow
            width: parent.width
            spacing: 24

            Rectangle {
                width: 72
                height: 72
                radius: 22
                color: Theme.wash(page.phase === "failed" ? Theme.bad : page.total > 0 || page.phase === "updating" || CenterState.updatesPending < 0 ? Theme.accent : Theme.good, 0.16)
                Layout.alignment: Qt.AlignTop
                KIcon {
                    anchors.centerIn: parent
                    visible: page.phase !== "updating" && page.phase !== "checking"
                    name: page.phase === "failed" ? "state-error-symbolic"
                        : page.total > 0 || CenterState.updatesPending < 0 ? "system-software-update-symbolic" : "emblem-ok-symbolic"
                    size: 34
                    color: page.phase === "failed" ? Theme.bad : page.total > 0 || CenterState.updatesPending < 0 ? Theme.accent : Theme.good
                }
                Spinner {
                    anchors.centerIn: parent
                    visible: page.phase === "updating" || page.phase === "checking"
                    size: 34
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: page.phase === "updating" ? "Updating Klevix…"
                        : page.phase === "checking" ? "Checking for updates…"
                        : page.phase === "done" ? "All done"
                        : page.phase === "failed" ? "The update did not finish"
                        : page.total > 0 ? page.total + (page.total === 1 ? " update is" : " updates are") + " ready"
                        : CenterState.updatesPending < 0 ? "Check for updates" : "You're up to date"
                    color: Theme.text
                    font.family: Theme.display
                    font.pixelSize: Theme.title + 2
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
                Text {
                    text: page.phase === "done" || page.phase === "failed" ? page.resultText
                        : page.phase === "updating" ? (CenterState.updateSnapshot ? "You can keep working. A snapshot was taken first." : "You can keep working.")
                        : page.total > 0 ? (CenterState.updatesPending > 0 ? CenterState.updatesPending + " system" : "")
                                           + (CenterState.updatesPending > 0 && CenterState.flatpakUpdates > 0 ? " and " : "")
                                           + (CenterState.flatpakUpdates > 0 ? CenterState.flatpakUpdates + " app" : "")
                                           + " update" + (page.total === 1 ? "" : "s") + ". " + page.checkedText() + "."
                        : page.checkedText() + "."
                    color: Theme.textMuted
                    font.pixelSize: Theme.textBody + 1
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                RowLayout {
                    Layout.topMargin: 12
                    spacing: 10
                    KButton {
                        visible: page.phase !== "updating" && page.phase !== "checking"
                        text: page.total > 0 ? "Install now" : "Update now"
                        kind: "primary"
                        iconName: "download-symbolic"
                        onClicked: CenterState.startUpdate(false)
                    }
                    KButton {
                        visible: page.phase !== "updating" && page.phase !== "checking"
                        text: "Check again"
                        onClicked: CenterState.startUpdate(true)
                    }
                }
            }
        }
    }

    Banner {
        Layout.fillWidth: true
        visible: page.restart
        tone: "info"
        title: "Restart when it suits you"
        text: "A new kernel or system libraries are installed. Klevix never restarts on its own."
        actionText: "Restart…"
        onAction: Desktop.startDetached("dbus-send", ["--session", "--type=method_call", "--dest=org.kde.LogoutPrompt",
                                                      "/LogoutPrompt", "org.kde.LogoutPrompt.promptReboot"])
    }

    // --- Live steps ---------------------------------------------------------------------

    Card {
        Layout.fillWidth: true
        visible: page.steps.length > 0
        implicitHeight: stepCol.implicitHeight + 40
        ColumnLayout {
            id: stepCol
            width: parent.width
            spacing: 12
            Repeater {
                model: page.steps
                delegate: RowLayout {
                    required property var modelData
                    spacing: 12
                    Layout.fillWidth: true
                    Item {
                        width: 20
                        height: 20
                        Spinner { anchors.centerIn: parent; size: 16; visible: modelData.kind === "running" }
                        KIcon {
                            anchors.centerIn: parent
                            visible: modelData.kind !== "running"
                            size: 18
                            name: modelData.kind === "done" ? "emblem-ok-symbolic" : modelData.kind === "failed" ? "state-error-symbolic"
                                : modelData.kind === "warning" ? "state-warning-symbolic" : "document-revert-symbolic"
                            color: modelData.kind === "done" ? Theme.good : modelData.kind === "failed" ? Theme.bad
                                 : modelData.kind === "warning" ? Theme.warning : Theme.info
                        }
                    }
                    Text {
                        text: modelData.text
                        color: modelData.kind === "running" ? Theme.text : Theme.textMuted
                        font.pixelSize: Theme.textBody
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }

    // --- How updates work ---------------------------------------------------------------

    GridLayout {
        Layout.fillWidth: true
        columns: page.width > 900 ? 3 : 1
        columnSpacing: 16
        rowSpacing: 16
        Repeater {
            model: [
                { icon: "document-revert-symbolic", title: "Snapshot first",
                  text: "Every update starts with a snapshot. If something breaks, go back in Snapshots or from the boot menu." },
                { icon: "system-reboot-symbolic", title: "Never a forced restart",
                  text: "Updates install while you work. You decide when to restart." },
                { icon: CenterState.updateMode === "auto" ? "emblem-ok-symbolic" : "notifications-symbolic",
                  title: CenterState.updateMode === "auto" ? "Installed automatically" : "You are notified",
                  text: CenterState.updateMode === "auto" ? "Klevix checks daily and installs updates by itself."
                                                          : "Klevix checks daily and tells you when updates are ready.",
                  action: "Change" }
            ]
            delegate: Card {
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: infoCol.implicitHeight + 40
                ColumnLayout {
                    id: infoCol
                    width: parent.width
                    spacing: 8
                    KIcon { name: modelData.icon; size: 22; color: Theme.accent }
                    Text {
                        text: modelData.title
                        color: Theme.text
                        font.weight: Font.DemiBold
                        font.pixelSize: Theme.textBody + 1
                        Layout.topMargin: 4
                    }
                    Text {
                        text: modelData.text
                        color: Theme.textMuted
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    KButton {
                        visible: !!modelData.action
                        text: modelData.action || ""
                        kind: "ghost"
                        onClicked: Desktop.startDetached("klevix-settings", ["--page", "updates"])
                    }
                }
            }
        }
    }
}
