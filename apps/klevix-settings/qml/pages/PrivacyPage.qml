// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Privacy: usage statistics and crash reports, both off by default. Read
// with `klevix privacy`, changed with administrator rights.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    title: "Privacy"
    subtitle: "Klevix is private by default. Nothing is sent unless you turn it on."
    headerActions: SettingsSearch {}

    property bool known: false
    property bool telemetry: false
    property bool crashReports: false

    Cli {
        id: statusCli
        quiet: true
        onEvent: data => {
            if (data.event !== "privacy") return
            page.telemetry = !!data.telemetry
            page.crashReports = !!data.crash_reports
            page.known = true
        }
    }
    Cli {
        id: setCli
        onSucceeded: statusCli.run(["privacy"])
        onFailed: statusCli.run(["privacy"])
    }
    Component.onCompleted: statusCli.run(["privacy"])

    function apply(telemetry, crashReports) {
        setCli.run(["privacy", "--telemetry", telemetry ? "on" : "off",
                    "--crash-reports", crashReports ? "on" : "off"], true)
    }

    Banner {
        visible: !page.known && !statusCli.running
        Layout.fillWidth: true
        tone: "info"
        title: "These settings can't be read here"
        text: "The klevix system tool isn't available here, so these settings can't be shown or changed."
    }

    RowGroup {
        SettingRow {
            title: "Usage statistics"
            description: "At most once a day: the Klevix version, a hardware summary, start-up time, memory use at rest, language and region, and whether lite mode is on. No personal data."
            iconName: "view-statistics-symbolic"
            Spinner { visible: setCli.running; size: 16 }
            KSwitch {
                checked: page.telemetry
                enabled: page.known && !setCli.running
                Accessible.name: "Usage statistics"
                onToggled: {
                    const wanted = checked
                    checked = Qt.binding(() => page.telemetry)
                    page.apply(wanted, page.crashReports)
                }
            }
        }
        SettingRow {
            last: true
            title: "Crash reports"
            description: "When something crashes: the Klevix version, the part that crashed and the error. Home folder paths, user names, IP addresses and host names are removed first."
            iconName: "emblem-important-symbolic"
            KSwitch {
                checked: page.crashReports
                enabled: page.known && !setCli.running
                Accessible.name: "Crash reports"
                onToggled: {
                    const wanted = checked
                    checked = Qt.binding(() => page.crashReports)
                    page.apply(page.telemetry, wanted)
                }
            }
        }
    }

    Text {
        text: "Statistics carry a random ID made when you turn them on and deleted when you turn them off. While you are signed in, they also carry your Klevix account."
        color: Theme.textMuted
        font.pixelSize: Theme.textBody - 1
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
    }

    SectionLabel { text: "More privacy settings" }

    RowGroup {
        KcmRow {
            module: "kcm_screenlocker"
            title: "Screen lock"
            description: "Lock the screen when you step away"
            iconName: "system-lock-screen-symbolic"
        }
        KcmRow {
            module: "kcm_baloofile"
            title: "File search"
            description: "Which folders are indexed for search. The index never leaves this computer."
            iconName: "system-search-symbolic"
        }
        SettingRow {
            clickable: true
            last: true
            title: "Privacy policy"
            description: "klevix.klembyte.com/privacy"
            iconName: "internet-web-browser-symbolic"
            onClicked: Desktop.openUrl("https://klevix.klembyte.com/privacy")
        }
    }
}
