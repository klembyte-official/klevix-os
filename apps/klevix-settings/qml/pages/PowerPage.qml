// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Power: the Klevix power profile with `klevix profile`. Reading it and
// going back to automatic run as the user; a fixed profile is kept with
// administrator rights so it survives the automatic switching.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    title: "Power"
    subtitle: "Speed, battery life and fan noise"
    headerActions: SettingsSearch {}

    property bool known: false
    property string profile: "auto"   // auto, gaming, efficient, quiet
    readonly property var profiles: ({
        auto: { label: "Automatic", icon: "battery-profile-balanced-symbolic",
                text: "Gaming while a game runs, efficient the rest of the time. Right for most people." },
        gaming: { label: "Gaming", icon: "battery-profile-performance-symbolic",
                  text: "Full speed all the time. Uses more power, and fans may be louder." },
        efficient: { label: "Efficient", icon: "battery-profile-balanced-symbolic",
                     text: "A balance of speed and battery life for everyday work." },
        quiet: { label: "Quiet", icon: "battery-profile-powersave-symbolic",
                 text: "Saves power and keeps the fans down. Good on battery or in a quiet room." }
    })
    readonly property var shown: profiles[profile] || profiles.auto

    Cli {
        id: statusCli
        quiet: true
        onEvent: data => {
            if (data.event !== "profile") return
            page.profile = data.automatic ? "auto" : (data.profile in page.profiles ? data.profile : "efficient")
            page.known = true
        }
    }
    Cli {
        id: setCli
        property string wanted: ""
        property bool triedAdmin: false
        quiet: wanted === "auto" && !triedAdmin
        onSucceeded: {
            if (quiet) Notifier.show("Power profile: automatic.", "good")
            statusCli.run(["profile"])
        }
        onFailed: message => {
            // Going back to automatic needs root only after a fixed choice.
            if (wanted === "auto" && !triedAdmin && message.indexOf("sudo") >= 0) {
                triedAdmin = true
                Qt.callLater(() => setCli.run(["profile", "auto"], true))
            } else {
                if (quiet) Notifier.show(message, "bad")
                statusCli.run(["profile"])
            }
        }
    }
    Component.onCompleted: statusCli.run(["profile"])

    function choose(value) {
        if (value === profile && known) return
        setCli.wanted = value
        setCli.triedAdmin = value !== "auto"
        setCli.run(["profile", value], value !== "auto")
    }

    PageIntro {
        iconName: page.shown.icon
        title: page.known ? page.shown.label : (statusCli.running ? "Checking…" : "Power profiles")
        text: page.known ? page.shown.text
                         : "Power profiles can't be read on this system right now."
    }

    RowGroup {
        SettingRow {
            last: true
            title: "Power profile"
            description: "How Klevix balances speed against power use"
            iconName: "speedometer-symbolic"
            Spinner { visible: setCli.running; size: 16 }
            Segmented {
                enabled: page.known && !setCli.running
                opacity: enabled ? 1 : 0.6
                model: [
                    { value: "auto", label: "Automatic" },
                    { value: "gaming", label: "Gaming" },
                    { value: "efficient", label: "Efficient" },
                    { value: "quiet", label: "Quiet" }
                ]
                value: page.known ? page.profile : ""
                Accessible.name: "Power profile"
                onActivated: v => page.choose(v)
            }
        }
    }

    SectionLabel { text: "Related" }

    RowGroup {
        KcmRow {
            module: "kcm_powerdevilprofilesconfig"
            title: "Battery and power saving"
            description: "Screen dimming, sleep, and what the power button and lid do"
            iconName: "battery-good-symbolic"
        }
        KcmRow {
            module: "kcm_energyinfo"
            title: "Energy use"
            description: "Battery health and how much power is used over time"
            iconName: "view-statistics-symbolic"
            last: true
        }
    }
}
