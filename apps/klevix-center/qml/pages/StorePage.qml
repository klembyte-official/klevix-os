// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The store: apps from the Klevix store (developer apps, checked against
// the hash the website pinned) and from Flathub, in one place.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui
import "Store.js" as Store

Item {
    id: root

    property Item shell
    property string source: "flathub" // "klevix" or "flathub"
    property int category: 0
    property string query: ""
    property var apps: []
    property int pageNumber: 1
    property bool more: false
    property bool loading: false
    property string error: ""
    property int klevixCount: -1
    property var selected: null
    property int requestId: 0

    function load(reset) {
        if (reset) {
            pageNumber = 1
            apps = []
        }
        loading = true
        error = ""
        const id = ++requestId
        const cat = Store.CATEGORIES[category]
        const done = (ok, status, list, hasMore) => {
            if (!root) return // the page was closed meanwhile
            if (id !== requestId) return
            loading = false
            if (!ok) {
                // The Klevix apps are listed even offline.
                if (reset && (cat.label === "System" || query)) apps = Store.systemApps(query)
                error = status === 0 ? "You seem to be offline. Check your connection and try again."
                      : "The store did not answer (error " + status + "). Try again in a moment."
                return
            }
            // The Klevix apps lead the System category, and show up in any search.
            const builtIn = reset && (cat.label === "System" || query) ? Store.systemApps(query) : []
            apps = (reset ? builtIn : apps).concat(list)
            more = hasMore
        }
        if (source === "klevix") {
            let path = "/center/apps?per_page=48&page=" + pageNumber
            if (cat.klevix) path += "&category=" + cat.klevix
            if (query) path += "&q=" + encodeURIComponent(query)
            Api.get(path, (ok, status, data) => {
                if (!root) return // the page was closed meanwhile
                const list = ok && data && data.data ? data.data.map(Store.fromKlevix) : []
                if (ok && !query && !cat.klevix && pageNumber === 1) root.klevixCount = data.meta ? data.meta.total : list.length
                done(ok, status, list, ok && data.meta && data.meta.page < data.meta.pages)
            })
        } else if (query) {
            Api.post(Store.FLATHUB + "/search", { query: query }, (ok, status, data) => {
                if (!root) return // the page was closed meanwhile
                const hits = ok && data && data.hits ? data.hits.filter(h => h.type === "desktop-application" || !h.type) : []
                done(ok, status, hits.slice(0, 60).map(Store.fromFlathub), false)
            })
        } else {
            const path = cat.flathub ? "/collection/category/" + cat.flathub : "/collection/popular"
            Api.get(Store.FLATHUB + path + "?per_page=36&page=" + pageNumber, (ok, status, data) => {
                if (!root) return // the page was closed meanwhile
                const hits = ok && data && data.hits ? data.hits : []
                done(ok, status, hits.map(Store.fromFlathub), ok && data.totalPages > pageNumber)
            })
        }
    }

    Component.onCompleted: {
        if (CenterState.openApp) {
            selected = CenterState.openApp
            source = selected.source || "flathub"
            CenterState.openApp = null
        }
        // Show the Klevix store first once it has apps.
        Api.get("/center/apps?per_page=1", (ok, status, data) => {
            if (!root) return // the page was closed meanwhile
            root.klevixCount = ok && data && data.meta ? data.meta.total : 0
        })
        load(true)
    }

    Timer {
        id: debounce
        interval: 350
        onTriggered: root.load(true)
    }

    Page {
        id: list
        anchors.fill: parent
        visible: root.selected === null
        title: "Store"
        subtitle: root.source === "klevix" ? "Apps from Klevix developers. Every download is checked before it installs."
                                           : "Thousands of apps from Flathub, each in its own sandbox."

        headerActions: KTextField {
            id: search
            placeholderText: "Search apps"
            iconName: "search-symbolic"
            implicitWidth: 280
            onTextChanged: {
                root.query = text.trim()
                debounce.restart()
            }
            Keys.onEscapePressed: text = ""
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Segmented {
                model: [
                    { value: "klevix", label: "Klevix store" + (root.klevixCount > 0 ? "  " + root.klevixCount : "") },
                    { value: "flathub", label: "Flathub" }
                ]
                value: root.source
                onActivated: value => {
                    if (value === root.source) return
                    root.source = value
                    root.load(true)
                }
            }
            Item { Layout.fillWidth: true }
        }

        Flickable {
            Layout.fillWidth: true
            implicitHeight: 34
            contentWidth: chips.implicitWidth
            clip: true
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            Row {
                id: chips
                spacing: 8
                Repeater {
                    model: Store.CATEGORIES
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool active: root.category === index
                        width: chipText.implicitWidth + 28
                        height: 32
                        radius: 16
                        color: active ? Theme.accent : chipMouse.containsMouse ? Theme.surfaceHover : Theme.surface
                        border.width: active ? 0 : 1
                        border.color: Theme.line
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.label
                        Keys.onSpacePressed: chipMouse.clicked(null)
                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            text: modelData.label
                            color: parent.active ? Theme.onAccent : Theme.text
                            font.pixelSize: Theme.textBody - 1
                            font.weight: parent.active ? Font.DemiBold : Font.Medium
                        }
                        MouseArea {
                            id: chipMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.category = index
                                root.load(true)
                            }
                        }
                    }
                }
            }
        }

        Banner {
            Layout.fillWidth: true
            visible: root.error.length > 0
            tone: "bad"
            title: "The store could not be loaded"
            text: root.error
            actionText: "Try again"
            onAction: root.load(true)
        }

        Card {
            Layout.fillWidth: true
            visible: !root.loading && root.error.length === 0 && root.apps.length === 0
            implicitHeight: 220
            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width, 420)
                spacing: 10
                KIcon {
                    Layout.alignment: Qt.AlignHCenter
                    name: root.source === "klevix" && !root.query ? "package-symbolic" : "search-symbolic"
                    size: 40
                    color: Theme.textFaint
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root.query ? "Nothing found for “" + root.query + "”"
                        : root.source === "klevix" ? "The Klevix store opens soon" : "No apps here yet"
                    color: Theme.text
                    font.pixelSize: Theme.textLarge
                    font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: root.source === "klevix" && !root.query
                          ? "Developers are submitting their first apps. Meanwhile, everything on Flathub is one click away."
                          : "Try another word, or look on the other source."
                    color: Theme.textMuted
                }
                KButton {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 6
                    visible: root.source === "klevix"
                    text: "Browse Flathub"
                    kind: "primary"
                    onClicked: {
                        root.source = "flathub"
                        root.load(true)
                    }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: Math.max(1, Math.floor((list.width - 72) / 270))
            columnSpacing: 16
            rowSpacing: 16
            Repeater {
                model: root.apps
                delegate: AppCard {
                    required property var modelData
                    Layout.fillWidth: true
                    app: modelData
                    onClicked: root.selected = modelData
                }
            }
        }

        Spinner {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 12
            visible: root.loading
            size: 28
        }

        KButton {
            Layout.alignment: Qt.AlignHCenter
            visible: root.more && !root.loading
            text: "Show more"
            onClicked: {
                root.pageNumber++
                root.load(false)
            }
        }
    }

    Loader {
        anchors.fill: parent
        active: root.selected !== null
        sourceComponent: AppDetails {
            app: root.selected
            onBack: root.selected = null
        }
    }
}
