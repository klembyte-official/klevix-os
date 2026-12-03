// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// One `klevix --json ...` call. Status calls run as the user; changes that
// need administrator rights run through pkexec (one password prompt). The
// result is shown as a toast unless `quiet` is set: the CLI's own message
// on success, its error message (or stderr) on failure.

import QtQuick
import org.klevix.ui

QtObject {
    id: cli

    property bool quiet: false
    readonly property bool running: process.running
    readonly property bool available: Desktop.hasProgram("klevix")
    property bool admin: false
    property string errorText: ""
    property string doneText: ""

    signal event(var data)
    signal succeeded(string message)
    signal failed(string message)

    function run(args, asAdmin) {
        if (process.running) return false
        admin = !!asAdmin
        errorText = ""
        doneText = ""
        if (!available) {
            finish(false, "The klevix system tool is not installed, so this can't be changed here.")
            return false
        }
        const full = ["--json"].concat(args)
        const started = admin ? process.startAdmin("klevix", full) : process.start("klevix", full)
        if (!started) {
            finish(false, "Could not start the klevix system tool.")
            return false
        }
        return true
    }

    function finish(ok, message) {
        if (!quiet && message.length) Notifier.show(message, ok ? "good" : "bad")
        if (ok) succeeded(message)
        else failed(message)
    }

    function lastLine(text) {
        const lines = (text || "").split("\n").map(l => l.trim()).filter(l => l.length > 0)
        return lines.length ? lines[lines.length - 1] : ""
    }

    function sentence(text) {
        if (!text.length) return text
        const s = text.charAt(0).toUpperCase() + text.slice(1)
        return /[.!?]$/.test(s) ? s : s + "."
    }

    property Process process: Process {
        onJsonEvent: data => {
            if (data.event === "error") cli.errorText = data.message || ""
            else if (data.event === "done" && data.message) cli.doneText = data.message
            cli.event(data)
        }
        onFinished: (code, output, errors) => {
            if (code === 0 || code === 4) {
                cli.finish(true, cli.doneText)
            } else if (cli.admin && code === 126) {
                cli.finish(false, "Cancelled: no change was made.")
            } else if (cli.admin && code === 127) {
                cli.finish(false, "Not allowed: your account can't change this setting.")
            } else {
                const why = cli.errorText || cli.lastLine(errors)
                cli.finish(false, why.length ? cli.sentence(why) : "That didn't work (error " + code + ").")
            }
        }
    }
}
