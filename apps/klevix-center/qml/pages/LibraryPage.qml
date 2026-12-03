// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Your apps: everything installed as a Flatpak, with open and remove, store
// updates (verified like installs), and notices for store apps that went
// under review or were removed from the store.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui
import "Store.js" as Store

Page {
    id: page

    property Item shell
    property string filter: ""
    // flatpak_id -> newer store app (Klevix store apps with a newer approved version)
    property var storeUpdates: ({})
    property string confirmRemove: ""

    title: "Your apps"
    subtitle: CenterState.installedLoaded ? CenterState.installed.length + " apps installed" : "Loading…"

    headerActions: KTextField {
        placeholderText: "Filter"
        iconName: "search-symbolic"
        implicitWidth: 220
        onTextChanged: page.filter = text.trim().toLowerCase()
    }

    function checkStoreUpdates() {
        page.storeUpdates = ({})
        for (const app of CenterState.installed) {
            const record = CenterState.storeRecord(app.id)
            if (!record || CenterState.storeFlags[app.id]) continue
            Api.get("/center/apps/" + encodeURIComponent(record.slug), (ok, status, data) => {
                if (!page) return // the page was closed meanwhile
                const now = CenterState.storeRecord(app.id)
                if (!ok || !data || data.flatpak_id !== app.id || !now) return
                const latest = Store.fromKlevix(data)
                if (latest.installable && latest.version && latest.version !== now.version) {
                    const u = Object.assign({}, page.storeUpdates)
                    u[app.id] = latest
                    page.storeUpdates = u
                }
            })
        }
    }

    Component.onCompleted: {
        CenterState.refreshInstalled()
        CenterState.refreshStoreStatus()
    }
    Connections {
        target: CenterState
        function onInstalledChanged() { page.checkStoreUpdates() }
        function onOperationFinished(id, kind, ok) {
            if (!ok || !page.storeUpdates[id]) return
            const u = Object.assign({}, page.storeUpdates)
            delete u[id]
            page.storeUpdates = u
        }
    }

    // Notices from the Klevix store for apps you have.
    Repeater {
        model: CenterState.installed.filter(a => !!CenterState.storeFlags[a.id])
        delegate: Banner {
            required property var modelData
            readonly property bool removed: CenterState.storeFlags[modelData.id] === "removed"
            Layout.fillWidth: true
            tone: "warning"
            title: modelData.name + (removed ? " was removed from the Klevix store" : " is under review")
            text: removed ? "It gets no more updates. You can keep it or uninstall it."
                          : "This app gets no more updates for now. Keep it or uninstall it."
            actionText: "Uninstall"
            onAction: CenterState.remove({ id: modelData.id, name: modelData.name, source: "klevix",
                                           slug: (CenterState.storeRecord(modelData.id) || {}).slug || "" })
        }
    }

    Banner {
        Layout.fillWidth: true
        visible: CenterState.flatpakUpdates > 0
        tone: "info"
        title: CenterState.flatpakUpdates + (CenterState.flatpakUpdates === 1 ? " app has" : " apps have") + " an update"
        text: "App updates install together with system updates, after a snapshot."
        actionText: "Go to updates"
        onAction: page.shell.go("updates")
    }

    Card {
        Layout.fillWidth: true
        visible: CenterState.installedLoaded && CenterState.installed.length === 0
        implicitHeight: 200
        ColumnLayout {
            anchors.centerIn: parent
            spacing: 10
            KIcon { Layout.alignment: Qt.AlignHCenter; name: "view-app-grid-symbolic"; size: 40; color: Theme.textFaint }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "No apps from the store yet"
                color: Theme.text
                font.pixelSize: Theme.textLarge
                font.weight: Font.DemiBold
            }
            KButton {
                Layout.alignment: Qt.AlignHCenter
                text: "Browse the store"
                kind: "primary"
                onClicked: page.shell.go("store")
            }
        }
    }

    Card {
        Layout.fillWidth: true
        visible: CenterState.installed.length > 0
        padding: 6
        implicitHeight: appList.implicitHeight + 12

        ColumnLayout {
            id: appList
            width: parent.width
            spacing: 0

            Repeater {
                model: CenterState.installed.filter(a => !page.filter || a.name.toLowerCase().indexOf(page.filter) >= 0
                                                        || a.id.toLowerCase().indexOf(page.filter) >= 0)
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property string busy: CenterState.busy[modelData.id] || ""
                    readonly property var record: CenterState.storeRecord(modelData.id)
                    readonly property var update: page.storeUpdates[modelData.id] || null
                    Layout.fillWidth: true
                    implicitHeight: 68
                    radius: Theme.radiusSmall
                    color: rowMouse.containsMouse ? Theme.surfaceHover : "transparent"

                    MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 14
                        KIcon {
                            name: row.modelData.id
                            size: 40
                            color: "transparent"
                        }
                        ColumnLayout {
                            spacing: 2
                            Layout.fillWidth: true
                            Text {
                                text: row.modelData.name
                                color: Theme.text
                                font.pixelSize: Theme.textBody + 1
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: (row.modelData.version ? row.modelData.version + "  ·  " : "") + row.modelData.id
                                color: Theme.textFaint
                                font.pixelSize: Theme.textSmall + 1
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                        Badge {
                            text: row.record ? "Klevix store" : row.modelData.origin === "flathub" ? "Flathub" : row.modelData.origin
                            tone: row.record ? "accent" : "neutral"
                            visible: text.length > 0
                        }
                        Spinner { visible: row.busy.length > 0; size: 18 }
                        KButton {
                            visible: !!row.update && row.busy.length === 0
                            text: "Update"
                            kind: "primary"
                            onClicked: CenterState.update(row.update)
                        }
                        KButton {
                            visible: row.busy.length === 0 && page.confirmRemove !== row.modelData.id
                            text: "Open"
                            onClicked: Desktop.launch(row.modelData.id)
                        }
                        KButton {
                            visible: row.busy.length === 0
                            text: page.confirmRemove === row.modelData.id ? "Remove " + row.modelData.name + "?" : ""
                            iconName: page.confirmRemove === row.modelData.id ? "" : "edit-delete-symbolic"
                            kind: page.confirmRemove === row.modelData.id ? "danger" : "ghost"
                            Accessible.name: "Remove " + row.modelData.name
                            onClicked: {
                                if (page.confirmRemove !== row.modelData.id) {
                                    page.confirmRemove = row.modelData.id
                                    return
                                }
                                page.confirmRemove = ""
                                CenterState.remove({ id: row.modelData.id, name: row.modelData.name,
                                                     source: row.record ? "klevix" : "flathub",
                                                     slug: row.record ? row.record.slug : "",
                                                     version: row.modelData.version })
                            }
                        }
                    }

                    Rectangle {
                        visible: row.index > 0
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        height: 1
                        color: Theme.line
                    }
                }
            }
        }
    }
}
