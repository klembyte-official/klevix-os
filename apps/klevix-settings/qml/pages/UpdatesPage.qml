// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Updates: status from `klevix update --status`, the mode (notify or
// install automatically, administrator), and the channel. Installing
// happens in Klevix Center.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    title: "Updates"
    subtitle: "Security fixes, new features and app updates"
    headerActions: SettingsSearch {}

    readonly property bool tester: Api.hasRole("tester")

    Component.onCompleted: Router.refreshUpdates()

    function openUpdates() {
        if (!Desktop.startDetached("klevix-center", ["--page", "updates"]))
            Notifier.show("Klevix Center isn't installed.", "bad")
    }

    Cli {
        id: modeCli
        onSucceeded: Router.refreshUpdates()
        onFailed: Router.refreshUpdates()
    }

    PageIntro {
        iconName: Router.pendingUpdates > 0 ? "update-high-symbolic" : "system-software-update-symbolic"
        title: Router.updatesSummary
        text: !Router.updatesKnown
              ? (Router.updatesLoading ? "Looking at the last check…" : "The update status isn't available here. Klevix Center can still check for and install updates.")
              : (Router.updatesChecked.length ? "Last checked " + Router.since(Router.updatesChecked) + ". " : "")
                + (Router.pendingUpdates > 0 ? "A snapshot is taken before installing, so you can always go back." : "Klevix checks for updates on its own.")
        actionText: Router.pendingUpdates > 0 ? "Install updates" : "Open updates"
        onAction: page.openUpdates()
    }

    Banner {
        visible: Router.restartNeeded
        Layout.fillWidth: true
        tone: "info"
        title: "Restart when it suits you"
        text: "Some updates take effect after a restart. Klevix never restarts on its own."
    }

    RowGroup {
        SettingRow {
            title: "When updates are ready"
            description: Router.updateMode === "auto"
                         ? "Installed in the background. A snapshot is taken first; Klevix never restarts on its own."
                         : "You get a notification and choose when to install."
            iconName: "notifications-symbolic"
            Spinner { visible: modeCli.running; size: 16 }
            Segmented {
                enabled: Router.updatesKnown && !modeCli.running
                opacity: enabled ? 1 : 0.6
                model: [
                    { value: "notify", label: "Notify me" },
                    { value: "auto", label: "Install automatically" }
                ]
                value: Router.updatesKnown ? Router.updateMode : ""
                Accessible.name: "When updates are ready"
                onActivated: v => {
                    if (v !== Router.updateMode) modeCli.run(["update", "--mode", v], true)
                }
            }
        }
        SettingRow {
            title: "Update channel"
            description: "Stable: tested updates for everyday use."
            iconName: "flag-symbolic"
            Badge {
                text: "Stable"
                tone: "good"
            }
        }
        SettingRow {
            visible: page.tester
            title: "Testing channel"
            description: "New versions before everyone else, for Klevix testers."
            iconName: "run-build-symbolic"
            Badge {
                text: "Coming in the beta"
                tone: "neutral"
            }
            KSwitch {
                checked: false
                enabled: false
                Accessible.name: "Testing channel, coming in the beta"
            }
        }
        SettingRow {
            clickable: true
            last: true
            title: "Update history and snapshots"
            description: "See what changed, or go back to how things were before an update"
            iconName: "view-calendar-symbolic"
            onClicked: page.openUpdates()
        }
    }
}
