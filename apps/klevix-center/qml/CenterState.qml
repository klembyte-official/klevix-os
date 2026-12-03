// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// What every Klevix Center page shares: update status, installed apps, the
// store's status feed for apps installed from the Klevix store, and the
// install/remove queue. One operation runs at a time.
//
// Store safety rule (docs/website/api-center.md): an app from the Klevix
// store is installed only from a file whose SHA256 matches the pinned hash,
// on every install and every update (VerifiedDownload refuses a mismatch).

pragma Singleton

import QtQuick
import QtCore
import org.klevix.ui

QtObject {
    id: state

    // --- Updates ---------------------------------------------------------------
    property int updatesPending: -1
    property string updatesChecked: ""
    property string updateMode: "notify"
    property bool restartNeeded: false
    property int flatpakUpdates: 0

    // --- Installed apps (Flatpak) ------------------------------------------------
    // [{ id, name, version, origin }]
    property var installed: []
    property bool installedLoaded: false
    // flatpak_id -> "under_review" | "removed" (from the Klevix store status feed)
    property var storeFlags: ({})

    // --- Queue -------------------------------------------------------------------
    // [{ kind: "install"|"remove"|"update", app }]; app: { id, name, source: "flathub"|"klevix", slug, version, download }
    property var queue: []
    property var current: null
    property string currentStep: ""
    property real currentProgress: -1
    // id -> "queued" | "downloading" | "installing" | "removing"
    property var busy: ({})

    // --- The running update or check (kept here so it survives page changes) ---
    // idle, checking, updating, done, failed
    property string updatePhase: "idle"
    property var updateSteps: []
    property string updateResult: ""
    property bool updateRestart: false
    property bool updateSnapshot: false

    function addUpdateStep(text, kind) {
        const s = updateSteps.slice()
        if (s.length && s[s.length - 1].kind === "running") s[s.length - 1].kind = "done"
        s.push({ text: text, kind: kind || "running" })
        updateSteps = s
    }

    function startUpdate(checkOnly) {
        if (updater.running) return
        updateSteps = []
        updateResult = ""
        updateSnapshot = false
        updatePhase = checkOnly ? "checking" : "updating"
        const args = checkOnly ? ["--json", "update", "--check"] : ["--json", "update"]
        if (!updater.startAdmin("klevix", args)) {
            updatePhase = "failed"
            updateResult = "The klevix tool is missing on this system."
        }
    }

    // --- A running rollback ----------------------------------------------------------
    property bool rollbackRunning: rollbacker.running
    property string rollbackDone: ""
    signal rollbackFinished()

    function startRollback(number) {
        if (rollbacker.running) return
        rollbackDone = ""
        rollbacker.startAdmin("klevix", ["--json", "rollback", String(number), "--yes"])
    }

    // An app another page asked the store to open: { source, id, slug }.
    property var openApp: null

    signal operationFinished(string id, string kind, bool ok, string message)

    function isInstalled(id) {
        for (let i = 0; i < installed.length; i++)
            if (installed[i].id === id) return true
        return false
    }
    function installedVersion(id) {
        for (let i = 0; i < installed.length; i++)
            if (installed[i].id === id) return installed[i].version
        return ""
    }
    function installedOf(id) {
        for (let i = 0; i < installed.length; i++)
            if (installed[i].id === id) return installed[i]
        return null
    }
    function storeRecord(id) {
        const all = JSON.parse(settings.storeInstalls || "{}")
        return all[id] || null
    }

    // --- Loading -----------------------------------------------------------------

    function refreshUpdates() {
        updateStatus.start("klevix", ["--json", "update", "--status"])
    }
    function refreshInstalled() {
        flatpakList.start("flatpak", ["list", "--app", "--columns=application,name,version,origin,installation"])
        flatpakUpdatesProc.start("flatpak", ["remote-ls", "--updates", "--app", "--columns=application"])
    }
    function refreshStoreStatus() {
        const records = JSON.parse(settings.storeInstalls || "{}")
        if (Object.keys(records).length === 0 && settings.statusCursor.length > 0)
            return
        const since = settings.statusCursor.length ? settings.statusCursor : "now"
        Api.get("/center/status?limit=100&since=" + encodeURIComponent(since), (ok, status, data) => {
            if (!ok || !data) return
            const flags = Object.assign({}, state.storeFlags)
            const saved = JSON.parse(settings.storeFlags || "{}")
            Object.assign(flags, saved)
            for (const change of (data.data || [])) {
                if (!records[change.flatpak_id]) continue
                if (change.status === "restored") delete flags[change.flatpak_id]
                else flags[change.flatpak_id] = change.status
            }
            state.storeFlags = flags
            settings.storeFlags = JSON.stringify(flags)
            if (data.next_cursor) settings.statusCursor = data.next_cursor
            if (data.has_more) state.refreshStoreStatus()
        })
    }

    // `klevix update` must not update Klevix store apps from their own remote
    // (that would skip the pinned SHA256): it reads this list and leaves them
    // to Klevix Center, which updates them only through a verified download.
    function saveStoreAppList(records) {
        const ids = Object.keys(records)
        Desktop.writeDataFile("store-apps", ids.length ? ids.join("\n") + "\n" : "")
    }

    Component.onCompleted: {
        saveStoreAppList(JSON.parse(settings.storeInstalls || "{}"))
        storeFlags = JSON.parse(settings.storeFlags || "{}")
        refreshUpdates()
        refreshInstalled()
        refreshStoreStatus()
    }

    // --- Queue -------------------------------------------------------------------

    function install(app) { enqueue("install", app) }
    function update(app) { enqueue("update", app) }
    function remove(app) { enqueue("remove", app) }

    function enqueue(kind, app) {
        // The Klevix apps come and go with Klevix itself.
        if (app.builtIn) return
        if (busy[app.id]) return
        const q = queue.slice()
        q.push({ kind: kind, app: app })
        queue = q
        setBusy(app.id, "queued")
        if (!current) next()
    }

    function setBusy(id, value) {
        const b = Object.assign({}, busy)
        if (value) b[id] = value
        else delete b[id]
        busy = b
    }

    function next() {
        if (queue.length === 0) {
            current = null
            currentStep = ""
            currentProgress = -1
            return
        }
        const q = queue.slice()
        current = q.shift()
        queue = q
        const app = current.app
        currentProgress = -1
        if (current.kind === "remove") {
            setBusy(app.id, "removing")
            currentStep = "Removing " + app.name
            const where = installedOf(app.id) && installedOf(app.id).user ? "--user" : "--system"
            runner.start("flatpak", ["uninstall", where, "-y", "--noninteractive", app.id])
        } else if (app.source === "klevix") {
            if (!app.download || !app.download.url) {
                finish(false, app.name + " has no download.")
                return
            }
            setBusy(app.id, "downloading")
            currentStep = "Downloading " + app.name
            const ext = app.download.format === "ref" ? ".flatpakref" : ".flatpak"
            if (!download.start(app.download.url, app.download.sha256, app.slug + ext))
                return // download.failed already reported why
        } else {
            setBusy(app.id, "installing")
            currentStep = (current.kind === "update" ? "Updating " : "Installing ") + app.name
            if (current.kind === "update")
                runner.start("flatpak", ["update", "--system", "-y", "--noninteractive", app.id])
            else
                runner.start("flatpak", ["install", "--system", "-y", "--noninteractive", "flathub", app.id])
        }
    }

    function installVerified(path) {
        const app = current.app
        setBusy(app.id, "installing")
        currentStep = "Installing " + app.name
        currentProgress = -1
        state.verifiedFile = path
        // An update of a store app installs the newer verified file over the old one.
        const args = ["install", "--system", "-y", "--noninteractive"]
        if (current.kind === "update") args.push("--reinstall")
        args.push(app.download.format === "ref" ? "--from" : "--bundle", path)
        runner.start("flatpak", args)
    }
    property string verifiedFile: ""

    function finish(ok, message) {
        const op = current
        if (verifiedFile.length) {
            download.discard(verifiedFile)
            verifiedFile = ""
        }
        if (ok && op.app.source === "klevix") {
            const records = JSON.parse(settings.storeInstalls || "{}")
            if (op.kind === "remove") delete records[op.app.id]
            else records[op.app.id] = { slug: op.app.slug, version: op.app.version }
            settings.storeInstalls = JSON.stringify(records)
            saveStoreAppList(records)
            if (Api.signedIn)
                Api.post("/center/installs", { slug: op.app.slug, version: op.app.version || "",
                                               event: op.kind === "remove" ? "uninstall" : op.kind }, null)
            if (op.kind === "remove") {
                const flags = Object.assign({}, storeFlags)
                delete flags[op.app.id]
                storeFlags = flags
                settings.storeFlags = JSON.stringify(flags)
            }
        }
        setBusy(op.app.id, "")
        operationFinished(op.app.id, op.kind, ok, message)
        Notifier.show(message, ok ? "good" : "bad")
        refreshInstalled()
        next()
    }

    // --- Workers -----------------------------------------------------------------

    property Settings settings: Settings {
        category: "store"
        property string storeInstalls: "{}"
        property string storeFlags: "{}"
        property string statusCursor: ""
    }

    property VerifiedDownload download: VerifiedDownload {
        onProgressChanged: state.currentProgress = total > 0 ? progress : -1
        onVerified: path => state.installVerified(path)
        onFailed: reason => state.finish(false, reason)
    }

    property Process runner: Process {
        onFinished: (code, output, errors) => {
            const op = state.current
            if (!op) return
            const verb = op.kind === "remove" ? "removed" : op.kind === "update" ? "updated" : "installed"
            if (code === 0) {
                state.finish(true, op.app.name + " is " + verb + ".")
            } else {
                const lines = (errors || output).trim().split("\n")
                const last = lines.length ? lines[lines.length - 1].replace(/^error:\s*/i, "") : ""
                state.finish(false, op.app.name + " could not be " + verb + (last ? ": " + last : "."))
            }
        }
    }

    property Process updater: Process {
        onJsonEvent: data => {
            switch (data.event) {
            case "step": state.addUpdateStep(data.message); break
            case "snapshot":
                state.updateSnapshot = true
                state.addUpdateStep(data.message, "info")
                break
            case "pending":
                if (state.updatePhase === "checking") state.updatesPending = data.count
                break
            case "warning": state.addUpdateStep(data.message, "warning"); break
            case "restart": state.updateRestart = true; break
            case "error": state.updateResult = data.message; break
            case "done": state.updateResult = data.message; break
            }
        }
        onFinished: (code, output, errors) => {
            const s = state.updateSteps.slice()
            if (s.length && s[s.length - 1].kind === "running") s[s.length - 1].kind = code === 0 ? "done" : "failed"
            state.updateSteps = s
            if (code === 0) {
                state.updatePhase = state.updatePhase === "checking" ? "idle" : "done"
            } else {
                // 126/127: the password prompt was closed or the program is missing.
                if (code === 126 || code === 127) state.updateResult = "Cancelled. Nothing was changed."
                else if (!state.updateResult) state.updateResult = (errors || "The update stopped.").trim().split("\n").pop()
                state.updatePhase = "failed"
            }
            state.refreshUpdates()
            state.refreshInstalled()
        }
    }

    property Process rollbacker: Process {
        onJsonEvent: data => {
            if (data.event === "done") state.rollbackDone = data.message
            else if (data.event === "error") Notifier.show(data.message, "bad")
        }
        onFinished: code => {
            if (code !== 0 && !state.rollbackDone && code !== 126 && code !== 127)
                Notifier.show("Could not go back to that snapshot.", "bad")
            state.rollbackFinished()
        }
    }

    property Process updateStatus: Process {
        onJsonEvent: data => {
            if (data.event !== "update-status") return
            state.updatesPending = data.pending !== undefined ? data.pending : -1
            state.updatesChecked = data.checked || ""
            state.updateMode = data.mode || "notify"
            state.restartNeeded = !!data.restart
        }
    }

    property Process flatpakList: Process {
        onFinished: (code, output) => {
            const apps = []
            if (code === 0) {
                for (const line of output.split("\n")) {
                    const f = line.split("\t")
                    if (f.length >= 2 && f[0].length)
                        apps.push({ id: f[0], name: f[1] || f[0], version: f[2] || "", origin: f[3] || "",
                                    user: (f[4] || "").trim() === "user" })
                }
            }
            apps.sort((a, b) => a.name.localeCompare(b.name))
            state.installed = apps
            state.installedLoaded = true
        }
    }

    property Process flatpakUpdatesProc: Process {
        onFinished: (code, output) => {
            const records = JSON.parse(state.settings.storeInstalls || "{}")
            state.flatpakUpdates = code === 0
                ? output.split("\n").map(l => l.trim()).filter(l => l.length && !records[l]).length : 0
        }
    }
}
