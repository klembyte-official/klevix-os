// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// What the user chose in Welcome, and the commands that apply it. Every
// system change goes through the klevix CLI (colours as the user, privacy
// with pkexec) or Flatpak (app installs). Without the CLI or a network the
// steps still work; they just say what could not be done.

pragma Singleton

import QtQuick
import org.klevix.ui

QtObject {
    id: wiz

    // Steps ask the window to move on (Get started on the intro).
    signal advance()

    readonly property bool hasCli: Desktop.hasProgram("klevix")
    readonly property bool hasFlatpak: Desktop.hasProgram("flatpak")
    readonly property string firstName: {
        const full = Desktop.realName.trim()
        const first = full.length ? full.split(/\s+/)[0] : ""
        return first.length ? first : Desktop.userName
    }

    // ---- Look ------------------------------------------------------------

    property bool dark: Desktop.dark
    property color accent: Desktop.accent
    readonly property var accents: [
        { name: "Spark Orange", hex: "#FF7A2F" },
        { name: "Coral", hex: "#FF5C7A" },
        { name: "Orchid", hex: "#C561E8" },
        { name: "Violet", hex: "#8B6CFF" },
        { name: "Ocean", hex: "#3D8BFF" },
        { name: "Lagoon", hex: "#1FB8C9" },
        { name: "Mint", hex: "#2FC98A" },
        { name: "Sunflower", hex: "#F2B705" }
    ]
    readonly property string accentName: {
        for (let i = 0; i < accents.length; i++)
            if (Qt.colorEqual(accents[i].hex, accent)) return accents[i].name
        return "Custom"
    }

    property var themeQueue: []
    property bool themeWarned: false
    property Process themeProcess: Process {
        onFinished: (code, output, errors) => {
            if (code !== 0 && !wiz.themeWarned) {
                wiz.themeWarned = true
                Notifier.show("The colours could not be changed right now. You can do it later in Settings.", "warning")
            }
            wiz.runNextTheme()
        }
    }

    function setDark(value) {
        if (value === dark) return
        dark = value
        queueTheme([value ? "--dark" : "--light"])
    }
    function setAccent(hex) {
        if (Qt.colorEqual(hex, accent)) return
        accent = hex
        queueTheme(["--accent", hex])
    }
    function queueTheme(args) {
        if (!hasCli) {
            if (!themeWarned) {
                themeWarned = true
                Notifier.show("Your choice is saved here, but the colours can only be changed on an installed Klevix system.", "warning")
            }
            return
        }
        // Only the latest accent matters when several clicks queue up.
        const kind = a => a[0] === "--accent" ? "accent" : "mode"
        const q = themeQueue.filter(a => kind(a) !== kind(args))
        q.push(args)
        themeQueue = q
        runNextTheme()
    }
    function runNextTheme() {
        if (themeProcess.running || !themeQueue.length) return
        const q = themeQueue.slice()
        const args = q.shift()
        themeQueue = q
        themeProcess.start("klevix", ["--json", "theme"].concat(args))
    }

    // ---- Apps ------------------------------------------------------------

    readonly property var catalog: [
        { id: "org.mozilla.firefox", name: "Firefox", kind: "Web browser" },
        { id: "org.mozilla.Thunderbird", name: "Thunderbird", kind: "Email and calendar" },
        { id: "org.libreoffice.LibreOffice", name: "LibreOffice", kind: "Office suite" },
        { id: "org.videolan.VLC", name: "VLC", kind: "Video player" },
        { id: "com.spotify.Client", name: "Spotify", kind: "Music" },
        { id: "com.discordapp.Discord", name: "Discord", kind: "Chat and voice" },
        { id: "com.valvesoftware.Steam", name: "Steam", kind: "Games" },
        { id: "com.obsproject.Studio", name: "OBS Studio", kind: "Streaming" },
        { id: "org.gimp.GIMP", name: "GIMP", kind: "Photo editing" },
        { id: "org.kde.krita", name: "Krita", kind: "Digital painting" },
        { id: "org.telegram.desktop", name: "Telegram", kind: "Messaging" },
        { id: "com.vscodium.codium", name: "VSCodium", kind: "Code editor" }
    ]
    function iconUrl(id) { return "https://dl.flathub.org/media/icons/128x128/" + id + ".png" }
    function appName(id) {
        for (let i = 0; i < catalog.length; i++)
            if (catalog[i].id === id) return catalog[i].name
        return id
    }

    property var selected: ({})
    readonly property int selectedCount: Object.keys(selected).filter(k => selected[k]).length
    function isSelected(id) { return !!selected[id] }
    function toggle(id) {
        const s = Object.assign({}, selected)
        if (s[id]) delete s[id]
        else s[id] = true
        selected = s
    }

    // One row per app being installed: appId, name, status (queued,
    // installing, done, failed), progress (0..1, or -1 while unknown), message.
    property ListModel installs: ListModel {}
    property int pending: 0
    property int finishedCount: 0
    property bool quitWhenIdle: false
    // The app being installed, by id (rows can be removed meanwhile).
    property string currentId: ""
    function rowOf(id) {
        for (let i = 0; i < installs.count; i++)
            if (installs.get(i).appId === id) return i
        return -1
    }

    function statusOf(id) {
        for (let i = 0; i < installs.count; i++)
            if (installs.get(i).appId === id) return installs.get(i).status
        return Welcome.flatpakInstalled(id) ? "installed" : ""
    }

    function startInstalls() {
        // Queue new choices and drop the ones that were unticked before they started.
        for (let i = installs.count - 1; i >= 0; i--) {
            const row = installs.get(i)
            if (row.status === "queued" && !selected[row.appId]) installs.remove(i)
        }
        for (const id in selected) {
            if (!selected[id] || Welcome.flatpakInstalled(id)) continue
            let known = false
            for (let i = 0; i < installs.count; i++)
                if (installs.get(i).appId === id) known = true
            if (!known)
                installs.append({ appId: id, name: appName(id), status: "queued", progress: -1, message: "" })
        }
        recount()
        runNextInstall()
    }
    function retry(index) {
        if (index < 0 || index >= installs.count) return
        installs.setProperty(index, "status", "queued")
        installs.setProperty(index, "progress", -1)
        installs.setProperty(index, "message", "")
        recount()
        runNextInstall()
    }
    function recount() {
        let p = 0, f = 0
        for (let i = 0; i < installs.count; i++) {
            const s = installs.get(i).status
            if (s === "queued" || s === "installing") p++
            else f++
        }
        pending = p
        finishedCount = f
        if (p === 0 && quitWhenIdle) Qt.quit()
    }
    function runNextInstall() {
        if (installProcess.running) return
        for (let i = 0; i < installs.count; i++) {
            if (installs.get(i).status !== "queued") continue
            if (!hasFlatpak) {
                installs.setProperty(i, "status", "failed")
                installs.setProperty(i, "message", "App installs need Flatpak, which is not on this system yet.")
                continue
            }
            currentId = installs.get(i).appId
            installs.setProperty(i, "status", "installing")
            installProcess.start("flatpak", ["install", "--system", "-y", "--noninteractive", "flathub", installs.get(i).appId])
            break
        }
        recount()
    }
    function friendlyError(text) {
        const t = text.toLowerCase()
        if (t.includes("resolve") || t.includes("network") || t.includes("connect") || t.includes("timeout")
                || t.includes("timed out") || t.includes("unable to load summary"))
            return "No connection to Flathub. Check your internet connection, then try again."
        if (t.includes("not authorized") || t.includes("authorization") || t.includes("permission"))
            return "Klevix was not allowed to install it. An administrator can install it from Klevix Center."
        if (t.includes("no space") || t.includes("disk"))
            return "There is not enough free space for it."
        return "It could not be installed this time. You can try again, or install it later from Klevix Center."
    }

    property Process installProcess: Process {
        onLine: text => {
            const row = wiz.rowOf(wiz.currentId)
            if (row < 0) return
            const m = text.match(/(\d{1,3})%/)
            if (m) wiz.installs.setProperty(row, "progress", Math.min(100, parseInt(m[1])) / 100)
        }
        onFinished: (code, output, errors) => {
            const i = wiz.rowOf(wiz.currentId)
            wiz.currentId = ""
            if (i >= 0 && i < wiz.installs.count) {
                const all = output + "\n" + errors
                if (code === 0 || /already installed/i.test(all)) {
                    wiz.installs.setProperty(i, "status", "done")
                    wiz.installs.setProperty(i, "progress", 1)
                } else {
                    wiz.installs.setProperty(i, "status", "failed")
                    wiz.installs.setProperty(i, "message", wiz.friendlyError(all))
                }
            }
            wiz.runNextInstall()
        }
    }

    // ---- Move from Windows -----------------------------------------------

    // Windows drives on this computer (a quick look as the user: no password).
    // The step shows only when there is one, or when it is opened directly.
    property var windowsDrives: []
    property bool migrateOpened: false
    property bool migrateStarted: false
    readonly property bool showMigrate: migrateOpened || windowsDrives.length > 0

    property Process windowsScan: Process {
        onJsonEvent: data => {
            if (data.event === "drive" && data.device)
                wiz.windowsDrives = wiz.windowsDrives.concat([{
                    device: data.device, label: data.label || "", size: Number(data.size) || 0,
                    locked: data.state === "locked"
                }])
        }
    }

    // The copy itself lives in Settings, so it carries on after Welcome closes.
    function openMigrate() {
        if (hasCli && Desktop.hasProgram("klevix-settings")
                && Desktop.startDetached("klevix-settings", ["--page", "migrate"])) {
            migrateStarted = true
            return true
        }
        Notifier.show("Move from Windows is part of Klevix Settings, which isn't installed here.", "warning")
        return false
    }

    // ---- Privacy ---------------------------------------------------------

    // What the user wants (off unless they turn it on here) ...
    property bool telemetry: false
    property bool crashReports: false
    // ... and what the system has now.
    property bool systemTelemetry: false
    property bool systemCrashReports: false
    property bool privacyTouched: false
    readonly property bool privacyDirty: telemetry !== systemTelemetry || crashReports !== systemCrashReports
    readonly property bool privacyBusy: privacyApply.running
    signal privacyDone(bool ok)

    function setTelemetry(on) { privacyTouched = true; telemetry = on }
    function setCrashReports(on) { privacyTouched = true; crashReports = on }

    property Process privacyRead: Process {
        onJsonEvent: data => {
            if (data.event !== "privacy") return
            wiz.systemTelemetry = !!data.telemetry
            wiz.systemCrashReports = !!data.crash_reports
            if (!wiz.privacyTouched) {
                wiz.telemetry = wiz.systemTelemetry
                wiz.crashReports = wiz.systemCrashReports
            }
        }
    }
    property Process privacyApply: Process {
        onFinished: (code, output, errors) => {
            if (code === 0) {
                wiz.systemTelemetry = wiz.telemetry
                wiz.systemCrashReports = wiz.crashReports
                wiz.privacyDone(true)
            } else {
                // Cancelled or failed: show what is really in effect.
                wiz.telemetry = wiz.systemTelemetry
                wiz.crashReports = wiz.systemCrashReports
                Notifier.show("Your privacy settings were not changed. You can change them any time in Settings.", "warning")
                wiz.privacyDone(false)
            }
        }
    }

    // Returns false when there is nothing to wait for.
    function applyPrivacy() {
        if (!privacyDirty) return false
        if (!hasCli || !privacyApply.startAdmin("klevix", ["--json", "privacy",
                "--telemetry", telemetry ? "on" : "off", "--crash-reports", crashReports ? "on" : "off"])) {
            telemetry = systemTelemetry
            crashReports = systemCrashReports
            Notifier.show("Privacy settings can only be changed on an installed Klevix system. Nothing is sent.", "warning")
            return false
        }
        return true
    }

    Component.onCompleted: {
        if (hasCli) {
            privacyRead.start("klevix", ["--json", "privacy"])
            windowsScan.start("klevix", ["--json", "migrate", "scan", "--drives-only"])
        }
    }
}
