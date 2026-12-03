// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// What every page shares: the page list, the search index, opening a page
// from anywhere, and the update status (also shown as the sidebar badge).

pragma Singleton

import QtQuick
import org.klevix.ui

QtObject {
    id: router

    signal open(string key)
    signal focusSearch()

    // The pages, in sidebar order. `file` is in pages/.
    readonly property var pages: [
        { key: "system", label: "System", icon: "computer-symbolic", file: "SystemPage.qml" },
        { key: "appearance", label: "Appearance", icon: "draw-brush-symbolic", file: "AppearancePage.qml" },
        { key: "display", label: "Display", icon: "monitor-symbolic", file: "DisplayPage.qml" },
        { key: "sound", label: "Sound", icon: "audio-volume-high-symbolic", file: "SoundPage.qml" },
        { key: "bluetooth", label: "Bluetooth", icon: "preferences-system-bluetooth-symbolic", file: "BluetoothPage.qml" },
        { key: "network", label: "Network & internet", icon: "network-wireless-symbolic", file: "NetworkPage.qml" },
        { key: "remote", label: "Remote desktop", icon: "network-server-symbolic", file: "RemoteDesktopPage.qml" },
        { key: "power", label: "Power", icon: "battery-profile-balanced-symbolic", file: "PowerPage.qml" },
        { key: "apps", label: "Apps", icon: "view-app-grid-symbolic", file: "AppsPage.qml" },
        { key: "migrate", label: "Move from Windows", icon: "document-import-symbolic", file: "MigratePage.qml" },
        { key: "accounts", label: "Accounts", icon: "user-symbolic", file: "AccountsPage.qml" },
        { key: "privacy", label: "Privacy", icon: "view-private-symbolic", file: "PrivacyPage.qml" },
        { key: "updates", label: "Updates", icon: "system-software-update-symbolic", file: "UpdatesPage.qml" },
        { key: "accessibility", label: "Accessibility", icon: "preferences-desktop-accessibility-symbolic", file: "AccessibilityPage.qml" },
        { key: "about", label: "About", icon: "help-about-symbolic", file: "AboutPage.qml", bottom: true }
    ]

    function pageEntry(key) {
        for (let i = 0; i < pages.length; i++)
            if (pages[i].key === key) return pages[i]
        return null
    }

    // Search: every setting a person might look for, with the words they
    // might use for it.
    readonly property var index: [
        { page: "system", title: "Device name and overview", keywords: "computer hostname pc home summary" },
        { page: "appearance", title: "Dark or light mode", keywords: "theme dark light night colour color scheme" },
        { page: "appearance", title: "Accent colour", keywords: "accent color colour highlight orange theme" },
        { page: "appearance", title: "Lite mode", keywords: "lite performance blur transparency animations slow old" },
        { page: "appearance", title: "Wallpaper", keywords: "background desktop picture image wallpaper" },
        { page: "appearance", title: "Fonts", keywords: "font typeface text" },
        { page: "appearance", title: "Icons", keywords: "icon theme" },
        { page: "display", title: "Resolution, scale and screens", keywords: "display monitor resolution scale scaling refresh rate arrange multiple screens hdr" },
        { page: "display", title: "Night light", keywords: "night light blue warm colour temperature evening" },
        { page: "display", title: "Screen lock", keywords: "lock screen timeout sleep" },
        { page: "sound", title: "Speakers and headphones", keywords: "sound audio output speaker headphones volume" },
        { page: "sound", title: "Microphone", keywords: "microphone input mic recording" },
        { page: "sound", title: "App volumes", keywords: "volume mixer apps applications" },
        { page: "sound", title: "Notification sounds", keywords: "notification alert sound" },
        { page: "bluetooth", title: "Bluetooth devices", keywords: "bluetooth pair device headphones mouse keyboard controller" },
        { page: "network", title: "Wi-Fi and Ethernet", keywords: "wifi wi-fi wireless ethernet cable network internet connection" },
        { page: "network", title: "VPN", keywords: "vpn wireguard openvpn tunnel" },
        { page: "network", title: "Proxy", keywords: "proxy" },
        { page: "network", title: "Firewall", keywords: "firewall security ports protection ufw" },
        { page: "network", title: "Remote sign-in (SSH)", keywords: "ssh remote terminal secure shell server" },
        { page: "remote", title: "Remote desktop", keywords: "remote desktop rdp control access another computer vm headless" },
        { page: "remote", title: "Allowed internet addresses", keywords: "remote ip address allow internet range" },
        { page: "power", title: "Power profile", keywords: "power profile gaming performance efficient quiet battery fan" },
        { page: "power", title: "Battery and power saving", keywords: "battery sleep suspend energy power saving lid" },
        { page: "apps", title: "Default apps", keywords: "default apps browser mail email file manager" },
        { page: "apps", title: "Startup apps", keywords: "startup autostart login boot" },
        { page: "apps", title: "App permissions", keywords: "permissions flatpak sandbox" },
        { page: "apps", title: "Get apps", keywords: "store install apps software download" },
        { page: "migrate", title: "Move from Windows", keywords: "windows migrate migration move transfer import copy files old computer pc switch" },
        { page: "migrate", title: "Import browser bookmarks", keywords: "bookmarks favorites favourites chrome edge firefox brave import windows" },
        { page: "migrate", title: "Copy files from a backup or USB drive", keywords: "backup usb drive external disk folder copy import documents pictures photos music videos" },
        { page: "accounts", title: "Klevix account", keywords: "account sign in login klevix profile" },
        { page: "accounts", title: "Users", keywords: "users password account add user avatar picture" },
        { page: "privacy", title: "Usage statistics", keywords: "telemetry statistics data privacy diagnostics" },
        { page: "privacy", title: "Crash reports", keywords: "crash reports bugs errors privacy" },
        { page: "privacy", title: "Privacy policy", keywords: "privacy policy data" },
        { page: "updates", title: "Updates", keywords: "update upgrade check install software security patches" },
        { page: "updates", title: "Automatic updates", keywords: "automatic auto install updates notify" },
        { page: "updates", title: "Update channel", keywords: "channel stable testing beta" },
        { page: "accessibility", title: "Accessibility", keywords: "accessibility a11y sticky keys screen reader orca" },
        { page: "accessibility", title: "Text size", keywords: "text size bigger larger font" },
        { page: "accessibility", title: "High contrast", keywords: "high contrast colour vision" },
        { page: "accessibility", title: "Zoom and magnifier", keywords: "zoom magnifier magnify" },
        { page: "about", title: "About this computer", keywords: "about version system info specs cpu ram memory gpu graphics disk" },
        { page: "about", title: "Copy system report", keywords: "report bug doctor diagnostics copy" },
        { page: "about", title: "Expert settings", keywords: "advanced expert system settings kde" }
    ]

    function search(text) {
        const words = text.toLowerCase().split(/\s+/).filter(w => w.length > 0)
        if (!words.length) return []
        const hits = []
        for (let i = 0; i < index.length; i++) {
            const entry = index[i]
            const page = pageEntry(entry.page)
            const title = entry.title.toLowerCase()
            const hay = title + " " + entry.keywords + " " + page.label.toLowerCase()
            if (!words.every(w => hay.indexOf(w) >= 0)) continue
            const score = title.startsWith(words[0]) ? 0 : title.indexOf(words[0]) >= 0 ? 1 : 2
            hits.push({ page: entry.page, title: entry.title, pageLabel: page.label, icon: page.icon, score: score })
        }
        hits.sort((a, b) => a.score - b.score)
        return hits.slice(0, 8)
    }

    // Accent colours offered on the Appearance page.
    readonly property var accents: [
        { name: "Spark Orange", color: "#FF7A2F" },
        { name: "Amber", color: "#F2B33D" },
        { name: "Coral", color: "#F2665A" },
        { name: "Rose", color: "#E8548E" },
        { name: "Violet", color: "#9B7BFF" },
        { name: "Indigo", color: "#6E7BFF" },
        { name: "Sky", color: "#3EA6F2" },
        { name: "Teal", color: "#22BFA8" },
        { name: "Green", color: "#4CBF6B" },
        { name: "Graphite", color: "#8C96A8" }
    ]

    function accentName(c) {
        for (let i = 0; i < accents.length; i++)
            if (Qt.colorEqual(accents[i].color, c)) return accents[i].name
        return "Custom colour"
    }

    // "5 minutes ago", "yesterday", or a date.
    function since(iso) {
        if (!iso) return ""
        const then = new Date(iso)
        if (isNaN(then.getTime())) return ""
        const minutes = Math.round((Date.now() - then.getTime()) / 60000)
        if (minutes < 1) return "just now"
        if (minutes < 60) return minutes === 1 ? "1 minute ago" : minutes + " minutes ago"
        const hours = Math.round(minutes / 60)
        if (hours < 24) return hours === 1 ? "1 hour ago" : hours + " hours ago"
        const days = Math.round(hours / 24)
        if (days === 1) return "yesterday"
        if (days < 7) return days + " days ago"
        return then.toLocaleDateString(Qt.locale(), Locale.ShortFormat)
    }

    // Update status from `klevix update --status` (no root needed).
    property bool updatesKnown: false
    property int pendingUpdates: 0
    property string updatesChecked: ""
    property string updateMode: "notify"
    property bool restartNeeded: false
    readonly property bool updatesLoading: updateCli.running
    readonly property string updatesSummary: {
        if (!updatesKnown) return updatesLoading ? "Checking…" : "Status not available"
        if (pendingUpdates > 0) return pendingUpdates === 1 ? "1 update available" : pendingUpdates + " updates available"
        if (pendingUpdates < 0) return "Not checked yet"
        return restartNeeded ? "Restart to finish updating" : "You're up to date"
    }

    function refreshUpdates() {
        updateCli.run(["update", "--status"])
    }

    property Cli updateCli: Cli {
        quiet: true
        onEvent: data => {
            if (data.event !== "update-status") return
            // -1 means no check has run yet; keep it apart from "0, up to date".
            const pending = Number(data.pending)
            router.pendingUpdates = isNaN(pending) ? -1 : pending
            router.updatesChecked = data.checked || ""
            router.updateMode = data.mode === "auto" ? "auto" : "notify"
            router.restartNeeded = !!data.restart
            router.updatesKnown = true
        }
    }
}
