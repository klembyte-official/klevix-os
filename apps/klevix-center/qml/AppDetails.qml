// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// One app: what it is, who makes it, what it may access, and install,
// open or remove. Descriptions are untrusted text and are shown as text.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui
import "Store.js" as Store

Page {
    id: details

    property var app: ({})
    property var info: null      // Klevix: /center/apps/{slug}; Flathub: appstream
    property var summary: null   // Flathub: /summary/{id}
    property string loadError: ""
    signal back()

    // A Klevix app itself: installed with Klevix, never removable.
    readonly property bool builtIn: !!app.builtIn
    readonly property string state: builtIn ? "" : CenterState.busy[app.id] || ""
    readonly property bool installed: builtIn || CenterState.isInstalled(app.id)
    readonly property var screenshots: {
        if (!info) return []
        if (app.source === "klevix") return (info.screenshots || []).filter(s => typeof s === "string" && s.startsWith("https://")).slice(0, 4)
        const shots = []
        for (const s of (info.screenshots || [])) {
            const sizes = s.sizes || []
            const pick = sizes.find(z => z.width === "752") || sizes.find(z => z.width === "624") || sizes[0]
            if (pick && pick.src && pick.src.startsWith("https://")) shots.push(pick.src)
            if (shots.length >= 4) break
        }
        return shots
    }
    readonly property var permissions: builtIn ? ["Part of the system: runs without a sandbox, like the desktop itself"]
        : app.source === "klevix"
        ? (info && info.permissions ? info.permissions : (app.permissions || [])).map(Store.permissionLabel)
        : Store.flathubPermissions(summary && summary.metadata ? summary.metadata.permissions : null)
    readonly property string description: builtIn ? (app.description || "") : !info ? "" : app.source === "klevix"
        ? Store.safeMarkdown(info.description_md || "") : Store.plainFromHtml(info.description || "")

    title: ""

    Component.onCompleted: {
        if (builtIn) {
            info = ({})
        } else if (app.source === "klevix") {
            Api.get("/center/apps/" + encodeURIComponent(app.slug), (ok, status, data) => {
                if (!details) return // the page was closed meanwhile
                if (ok) details.info = data
                else details.loadError = status === 404 ? "This app is no longer in the Klevix store." : "Could not load the details."
            })
        } else {
            Api.get(Store.FLATHUB + "/appstream/" + encodeURIComponent(app.id), (ok, status, data) => {
                if (!details) return // the page was closed meanwhile
                if (ok) details.info = data
                else details.loadError = "Could not load the details."
            })
            Api.get(Store.FLATHUB + "/summary/" + encodeURIComponent(app.id), (ok, status, data) => {
                if (!details) return // the page was closed meanwhile
                if (ok) details.summary = data
            })
        }
    }

    KButton {
        text: "Store"
        iconName: "go-previous-symbolic"
        kind: "ghost"
        onClicked: details.back()
        Keys.onEscapePressed: details.back()
        focus: true
    }

    // --- Header ---------------------------------------------------------------------

    Card {
        Layout.fillWidth: true
        padding: 24
        implicitHeight: headerRow.implicitHeight + 48
        clip: true

        Glow {
            width: 360
            height: 360
            x: -140
            y: -160
            color: Theme.accent
        }

        RowLayout {
            id: headerRow
            width: parent.width
            spacing: 22

            AppIcon {
                size: 96
                source: details.app.icon || ""
                name: details.app.name || ""
                Layout.alignment: Qt.AlignTop
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: details.app.name || ""
                    color: Theme.text
                    font.family: Theme.display
                    font.pixelSize: Theme.hero
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                RowLayout {
                    spacing: 8
                    Text {
                        text: details.app.developer || "Unknown developer"
                        color: Theme.textMuted
                        font.pixelSize: Theme.textBody
                    }
                    Badge {
                        visible: !!details.app.verified
                        text: "Verified"
                        tone: "good"
                    }
                    Badge {
                        text: details.builtIn ? "Part of Klevix" : details.app.source === "klevix" ? "Klevix store" : "Flathub"
                        tone: details.builtIn || details.app.source === "klevix" ? "accent" : "info"
                    }
                }
                Text {
                    text: details.app.summary || ""
                    color: Theme.text
                    font.pixelSize: Theme.textLarge
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                }
                RowLayout {
                    Layout.topMargin: 10
                    spacing: 10

                    KButton {
                        visible: !details.installed && details.state.length === 0
                        enabled: details.app.installable !== false
                        text: details.app.installable === false ? "Under review" : "Install"
                        kind: "primary"
                        iconName: "download-symbolic"
                        onClicked: CenterState.install(details.app)
                    }
                    KButton {
                        visible: details.installed && details.state.length === 0 && (!details.builtIn || !!details.app.launch)
                        text: "Open"
                        kind: "primary"
                        onClicked: Desktop.launch(details.builtIn ? details.app.launch : details.app.id)
                    }
                    Badge {
                        visible: details.builtIn
                        text: "Installed"
                        tone: "good"
                    }
                    KButton {
                        visible: details.installed && details.state.length === 0 && !details.builtIn
                        text: "Remove"
                        kind: "danger"
                        onClicked: CenterState.remove(details.app)
                    }
                    KButton {
                        visible: details.state.length > 0
                        enabled: false
                        busy: true
                        text: details.state === "queued" ? "Waiting…" : details.state === "downloading" ? "Downloading and checking…"
                            : details.state === "removing" ? "Removing…" : "Installing…"
                    }
                    Text {
                        visible: details.app.source === "klevix" && details.app.download && details.app.download.size_bytes > 0
                        text: details.app.download ? Store.formatSize(details.app.download.size_bytes) : ""
                        color: Theme.textMuted
                    }
                    Text {
                        visible: details.app.source !== "klevix" && details.summary && details.summary.download_size > 0
                        text: details.summary ? Store.formatSize(details.summary.download_size) + " download" : ""
                        color: Theme.textMuted
                    }
                }
            }
        }
    }

    Banner {
        Layout.fillWidth: true
        visible: details.loadError.length > 0
        tone: "warning"
        text: details.loadError
    }

    Banner {
        Layout.fillWidth: true
        visible: details.builtIn
        tone: "info"
        title: "Part of Klevix"
        text: "This app comes with Klevix and can't be uninstalled. It updates together with Klevix, under Updates."
    }

    Banner {
        Layout.fillWidth: true
        visible: details.app.source === "klevix"
        tone: "info"
        title: "Checked before it installs"
        text: "Klevix downloads the developer's file and compares it with the fingerprint the Klevix store approved. A changed file is never installed."
    }

    // --- Screenshots -----------------------------------------------------------------

    Flickable {
        Layout.fillWidth: true
        visible: details.screenshots.length > 0
        implicitHeight: 260
        contentWidth: shotRow.implicitWidth
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        Row {
            id: shotRow
            spacing: 14
            Repeater {
                model: details.screenshots
                delegate: Rectangle {
                    required property string modelData
                    width: 460
                    height: 258
                    radius: Theme.radius
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.line
                    clip: true
                    Image {
                        anchors.fill: parent
                        anchors.margins: 1
                        source: modelData
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 920
                    }
                }
            }
        }
    }

    // --- About and permissions ---------------------------------------------------------

    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        Card {
            Layout.fillWidth: true
            Layout.preferredWidth: 3
            Layout.alignment: Qt.AlignTop
            implicitHeight: aboutCol.implicitHeight + 40
            ColumnLayout {
                id: aboutCol
                width: parent.width
                spacing: 10
                Text {
                    text: "About this app"
                    color: Theme.text
                    font.pixelSize: Theme.textLarge
                    font.weight: Font.DemiBold
                }
                Text {
                    text: details.description.length ? details.description : (details.info ? "No description." : "Loading…")
                    textFormat: details.app.source === "klevix" ? Text.MarkdownText : Text.PlainText
                    color: Theme.textMuted
                    linkColor: Theme.accent
                    font.pixelSize: Theme.textBody
                    lineHeight: 1.25
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                    onLinkActivated: link => Desktop.openUrl(link)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 2
            Layout.alignment: Qt.AlignTop
            spacing: 16

            Card {
                Layout.fillWidth: true
                implicitHeight: permCol.implicitHeight + 40
                ColumnLayout {
                    id: permCol
                    width: parent.width
                    spacing: 10
                    Text {
                        text: "What it can access"
                        color: Theme.text
                        font.pixelSize: Theme.textLarge
                        font.weight: Font.DemiBold
                    }
                    Text {
                        visible: details.permissions.length === 0
                        text: details.summary || details.info ? "Nothing beyond its own sandbox." : "Loading…"
                        color: Theme.textMuted
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Repeater {
                        model: details.permissions
                        delegate: RowLayout {
                            required property string modelData
                            spacing: 10
                            Layout.fillWidth: true
                            Rectangle {
                                width: 6
                                height: 6
                                radius: 3
                                color: modelData.indexOf("All files") === 0 || modelData.indexOf("All devices") === 0
                                       || modelData.indexOf("Other access") === 0 ? Theme.warning : Theme.accent
                            }
                            Text {
                                text: modelData
                                color: Theme.text
                                font.pixelSize: Theme.textBody
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }

            Card {
                Layout.fillWidth: true
                implicitHeight: infoCol.implicitHeight + 40
                ColumnLayout {
                    id: infoCol
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: {
                            const rows = []
                            const i = details.info || {}
                            if (details.builtIn) {
                                if (Desktop.version) rows.push(["Version", "Klevix " + Desktop.version])
                                rows.push(["Licence", "GPL-3.0-or-later"])
                                rows.push(["Website", "https://klevix.klembyte.com"])
                                rows.push(["Package", details.app.package])
                            } else if (details.app.source === "klevix") {
                                if (details.app.version) rows.push(["Version", details.app.version])
                                if (details.app.rating && details.app.rating.count > 0)
                                    rows.push(["Rating", details.app.rating.average + " / 5 (" + details.app.rating.count + ")"])
                                if (i.homepage_url) rows.push(["Website", i.homepage_url])
                                if (i.source_url) rows.push(["Source code", i.source_url])
                            } else {
                                if (i.releases && i.releases.length) rows.push(["Version", i.releases[0].version])
                                if (i.project_license) rows.push(["Licence", i.project_license.replace(/LicenseRef-proprietary.*/, "Proprietary")])
                                if (i.urls && i.urls.homepage) rows.push(["Website", i.urls.homepage])
                                if (details.summary && details.summary.installed_size) rows.push(["Size", Store.formatSize(details.summary.installed_size)])
                            }
                            rows.push(["App ID", details.app.id || ""])
                            return rows
                        }
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 10
                            Text {
                                text: modelData[0]
                                color: Theme.textFaint
                                font.pixelSize: Theme.textBody - 1
                                Layout.preferredWidth: 86
                            }
                            Text {
                                // Untrusted: only plain https URLs become links.
                                readonly property bool link: /^https:\/\/[^\s"'<>&]+$/.test(modelData[1])
                                text: link ? "<a href=\"" + modelData[1] + "\">" + modelData[1].replace(/^https:\/\//, "") + "</a>" : modelData[1]
                                textFormat: link ? Text.StyledText : Text.PlainText
                                linkColor: Theme.accent
                                color: Theme.text
                                font.pixelSize: Theme.textBody - 1
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                onLinkActivated: url => Desktop.openUrl(url)
                            }
                        }
                    }
                    KButton {
                        visible: details.app.source === "klevix" && !!details.app.storeUrl
                        Layout.topMargin: 6
                        text: "Reviews on the Klevix website"
                        kind: "ghost"
                        onClicked: Desktop.openUrl(details.app.storeUrl)
                    }
                }
            }
        }
    }
}
