// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Move from Windows: what `klevix migrate scan` found, the user's choice, and
// the running `klevix migrate copy`. Kept in a singleton so a copy carries on
// (and its progress stays visible) when the page is closed.
//
// A copy from a Windows drive that is not mounted yet runs through pkexec
// (to mount it read-only); the CLI then copies as this user. Such a process
// can't be signalled from here, so Cancel also writes "cancel" into
// ~/.local/share/klevix/migrate-cancel, which the copy watches.

pragma Singleton

import QtQuick
import org.klevix.ui

QtObject {
    id: state

    readonly property bool available: Desktop.hasProgram("klevix")

    // The known folders, in the order the page lists them.
    readonly property var folderItems: [
        { key: "documents", label: "Documents", icon: "folder-documents-symbolic" },
        { key: "pictures", label: "Pictures", icon: "folder-pictures-symbolic" },
        { key: "desktop", label: "Desktop", icon: "user-desktop-symbolic" },
        { key: "downloads", label: "Downloads", icon: "folder-download-symbolic" },
        { key: "music", label: "Music", icon: "folder-music-symbolic" },
        { key: "videos", label: "Videos", icon: "folder-videos-symbolic" }
    ]

    // ---- Scan -------------------------------------------------------------------

    // Drives and folders: { source, device, label, size, state, message, mountpoint, folder }
    property var drives: []
    // Windows users (or backup folders): { key, source, name, path, items: { key: { bytes, files } },
    //   bookmarks, browsers: [], wallpaper }
    property var users: []
    property bool scanned: false
    property bool adminScanned: false
    property string scanError: ""
    readonly property bool scanning: scanner.running
    property bool scanAsAdmin: false
    property string selectedKey: ""
    readonly property var selectedUser: userOf(selectedKey)

    function userOf(key) {
        for (let i = 0; i < users.length; i++)
            if (users[i].key === key) return users[i]
        return null
    }
    function driveOf(source) {
        for (let i = 0; i < drives.length; i++)
            if (drives[i].source === source) return drives[i]
        return null
    }
    function userBytes(user) {
        if (!user) return 0
        let total = 0
        for (const k in user.items) total += user.items[k].bytes
        return total
    }
    function userFiles(user) {
        if (!user) return 0
        let total = 0
        for (const k in user.items) total += user.items[k].files
        return total
    }

    // Look for Windows drives: as the user (mounted drives only), or as
    // administrator (opens the others read-only for a moment).
    function scan(asAdmin) {
        if (scanner.running || !available) {
            if (!available) scanError = "The klevix system tool is not installed, so Windows drives can't be read here."
            return
        }
        scanAsAdmin = !!asAdmin
        scanError = ""
        const args = ["--json", "migrate", "scan"]
        const started = asAdmin ? scanner.startAdmin("klevix", args) : scanner.start("klevix", args)
        if (!started) scanError = "Could not start the klevix system tool."
    }

    function scanFolder(path) {
        if (scanner.running || !available || !path.length) return
        scanAsAdmin = false
        scanError = ""
        scanner.start("klevix", ["--json", "migrate", "scan", "--source-dir", path])
    }

    // Results from one scan replace what an earlier scan said about the same sources.
    property var seen: ({})
    function forgetSource(source) {
        if (seen[source]) return
        const s = Object.assign({}, seen)
        s[source] = true
        seen = s
        drives = drives.filter(d => d.source !== source)
        users = users.filter(u => u.source !== source)
    }
    function updateUser(key, change) {
        const list = users.slice()
        for (let i = 0; i < list.length; i++) {
            if (list[i].key !== key) continue
            list[i] = change(Object.assign({}, list[i]))
            users = list
            return
        }
    }

    property Process scanner: Process {
        onRunningChanged: if (running) state.seen = ({})
        onJsonEvent: data => {
            const key = (data.source || "") + "|" + (data.user || data.name || "")
            switch (data.event) {
            case "drive":
                state.forgetSource(data.source)
                state.drives = state.drives.concat([{
                    source: data.source, device: data.device || "", label: data.label || "",
                    size: Number(data.size) || 0, state: data.state || "", message: data.message || "",
                    mountpoint: data.mountpoint || "", folder: !data.device
                }])
                break
            case "user":
                state.users = state.users.concat([{
                    key: key, source: data.source, name: data.name, path: data.path || "",
                    items: ({}), bookmarks: 0, browsers: [], wallpaper: false
                }])
                if (!state.selectedKey.length || !state.userOf(state.selectedKey)) state.selectedKey = key
                break
            case "folder":
                state.updateUser(key, u => {
                    const items = Object.assign({}, u.items)
                    items[data.item] = { bytes: Number(data.bytes) || 0, files: Number(data.files) || 0 }
                    u.items = items
                    return u
                })
                break
            case "bookmarks":
                state.updateUser(key, u => {
                    u.bookmarks += Number(data.count) || 0
                    if (u.browsers.indexOf(data.browser) < 0) u.browsers = u.browsers.concat([data.browser])
                    return u
                })
                break
            case "wallpaper":
                state.updateUser(key, u => { u.wallpaper = true; return u })
                break
            case "error":
                state.scanError = data.message || ""
                break
            }
        }
        onFinished: (code, output, errors) => {
            if (code === 0) {
                state.scanned = true
                if (state.scanAsAdmin) state.adminScanned = true
            } else if (state.scanAsAdmin && (code === 126 || code === 127)) {
                state.scanError = code === 126 ? "" : "Your account isn't allowed to open drives. Ask an administrator."
            } else if (!state.scanError.length) {
                state.scanError = "Windows drives could not be read (error " + code + ")."
            }
            if (state.selectedKey.length && !state.userOf(state.selectedKey))
                state.selectedKey = state.users.length ? state.users[0].key : ""
        }
    }

    // ---- What to copy -------------------------------------------------------------

    // item -> chosen; unset means "chosen when there is something to copy".
    property var choices: ({})
    function canCopy(item) {
        const u = selectedUser
        if (!u) return false
        if (item === "bookmarks") return u.bookmarks > 0
        if (item === "wallpaper") return u.wallpaper
        return !!u.items[item] && u.items[item].files > 0
    }
    function isChosen(item) {
        if (!canCopy(item)) return false
        return choices[item] === undefined ? true : !!choices[item]
    }
    function choose(item, on) {
        const c = Object.assign({}, choices)
        c[item] = on
        choices = c
    }
    readonly property var chosenItems: {
        const list = []
        const keys = folderItems.map(f => f.key).concat(["bookmarks", "wallpaper"])
        for (let i = 0; i < keys.length; i++)
            if (isChosen(keys[i])) list.push(keys[i])
        return list
    }
    readonly property real chosenBytes: {
        const u = selectedUser
        if (!u) return 0
        let total = 0
        for (let i = 0; i < chosenItems.length; i++)
            if (u.items[chosenItems[i]]) total += u.items[chosenItems[i]].bytes
        return total
    }
    readonly property int chosenFiles: {
        const u = selectedUser
        if (!u) return 0
        let total = 0
        for (let i = 0; i < chosenItems.length; i++)
            if (u.items[chosenItems[i]]) total += u.items[chosenItems[i]].files
        return total
    }

    // ---- Copy ---------------------------------------------------------------------

    // idle, copying, done, cancelled, failed
    property string phase: "idle"
    readonly property bool copying: copier.running
    property real bytesDone: 0
    property real bytesTotal: 0
    property int filesDone: 0
    property int filesTotal: 0
    property string current: ""
    property string step: ""
    property double startedAt: 0
    property double lastTick: 0
    property string resultText: ""
    property int copied: 0
    property int skipped: 0
    property var problems: []
    property int problemCount: 0
    property int onlineOnly: 0
    property var folders: ({})
    property bool wallpaperApplied: false
    property string copyName: ""
    property bool cancelling: false

    readonly property real fraction: bytesTotal > 0 ? Math.min(1, bytesDone / bytesTotal)
                                   : filesTotal > 0 ? filesDone / filesTotal : 0
    readonly property string etaText: {
        if (phase !== "copying" || bytesDone <= 0 || bytesTotal <= 0) return ""
        const elapsed = (lastTick - startedAt) / 1000
        if (elapsed < 3) return ""
        const left = (bytesTotal - bytesDone) / (bytesDone / elapsed)
        if (left < 60) return "Less than a minute left"
        return "About " + Desktop.formatDuration(left) + " left"
    }

    function startCopy() {
        const u = selectedUser
        if (!u || copier.running || !chosenItems.length) return
        const drive = driveOf(u.source)
        let args = ["--json", "migrate", "copy", "--items", chosenItems.join(","), "--watch-cancel"]
        let admin = false
        if (drive && !drive.folder && !drive.mountpoint.length) {
            args = args.concat(["--device", drive.device, "--user", u.name])
            admin = true
        } else {
            const root = drive && drive.mountpoint.length ? drive.mountpoint : u.source
            args = args.concat(["--source-dir", root])
            if (!drive || drive.state === "ready") args = args.concat(["--user", u.name])
        }
        Desktop.writeDataFile("migrate-cancel", "")
        phase = "copying"
        cancelling = false
        copyName = u.name
        bytesDone = 0; bytesTotal = 0; filesDone = 0; filesTotal = 0
        current = ""
        step = "Getting ready…"
        resultText = ""
        copied = 0; skipped = 0
        problems = []; problemCount = 0; onlineOnly = 0
        folders = ({})
        wallpaperApplied = false
        startedAt = Date.now()
        lastTick = startedAt
        const started = admin ? copier.startAdmin("klevix", args) : copier.start("klevix", args)
        if (!started) {
            phase = "failed"
            resultText = "Could not start the klevix system tool."
        }
    }

    function cancel() {
        if (!copier.running) return
        cancelling = true
        Desktop.writeDataFile("migrate-cancel", "cancel")
        copier.cancel()
    }

    function reset() {
        if (copier.running) return
        phase = "idle"
    }

    property Process copier: Process {
        onJsonEvent: data => {
            switch (data.event) {
            case "step":
                state.step = data.message || ""
                break
            case "plan":
                state.bytesTotal = Number(data.bytes_total) || 0
                state.filesTotal = Number(data.files_total) || 0
                state.startedAt = Date.now()
                break
            case "progress":
                state.bytesDone = Number(data.bytes_done) || 0
                state.bytesTotal = Number(data.bytes_total) || state.bytesTotal
                state.filesDone = Number(data.files_done) || 0
                state.filesTotal = Number(data.files_total) || state.filesTotal
                state.current = data.current || ""
                state.lastTick = Date.now()
                break
            case "wallpaper":
                state.wallpaperApplied = !!data.applied
                break
            case "problems":
                state.problems = data.files || []
                state.problemCount = Number(data.count) || 0
                state.onlineOnly = Number(data.online_only) || 0
                break
            case "done":
                state.copied = Number(data.copied) || 0
                state.skipped = Number(data.skipped) || 0
                state.folders = data.folders || ({})
                state.resultText = data.message || ""
                break
            case "cancelled":
                state.resultText = data.message || ""
                break
            case "error":
                state.resultText = data.message || ""
                break
            }
        }
        onFinished: (code, output, errors) => {
            Desktop.writeDataFile("migrate-cancel", "")
            if (code === 0) {
                state.phase = "done"
                Notifier.show("Your files from Windows are here.", "good")
            } else if (state.cancelling) {
                state.phase = "cancelled"
                if (!state.resultText.length) state.resultText = "Stopped. Everything copied so far is kept."
            } else if (code === 126) {
                state.phase = "idle"
            } else {
                state.phase = "failed"
                if (!state.resultText.length)
                    state.resultText = code === 127 ? "Your account isn't allowed to open drives. Ask an administrator."
                                                    : "The copy stopped (error " + code + ")."
                else
                    state.resultText = state.resultText.charAt(0).toUpperCase() + state.resultText.slice(1)
            }
            state.cancelling = false
        }
    }
}
