// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Move from Windows: copy documents, pictures, music, videos, bookmarks and
// the wallpaper from a Windows drive, a backup or a USB drive, with
// `klevix migrate scan|copy`. Windows is only read, never changed; nothing
// already in the home folder is replaced. The copy runs in MigrateState, so
// it carries on when this page is closed.

import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import org.klevix.ui

Page {
    id: page

    title: "Move from Windows"
    subtitle: "Bring your files over"
    headerActions: SettingsSearch {}

    readonly property var user: MigrateState.selectedUser
    readonly property bool busy: MigrateState.copying || MigrateState.scanning
    // Drives worth showing without a user on them (locked, needs a look...).
    readonly property var otherDrives: MigrateState.drives.filter(d => d.state !== "ready" && d.state !== "folder"
                                                                  && !(d.state === "no-windows" && d.size < 4e9))

    Component.onCompleted: {
        if (!MigrateState.scanned && !MigrateState.scanning && MigrateState.phase === "idle")
            MigrateState.scan(false)
    }

    function bytes(n) { return Desktop.formatBytes(n) }
    function plural(n, one, many) { return n === 1 ? "1 " + one : n.toLocaleString(Qt.locale(), "f", 0) + " " + many }
    function itemSummary(item) {
        const u = page.user
        if (!u) return ""
        if (item === "bookmarks")
            return u.bookmarks > 0 ? plural(u.bookmarks, "bookmark", "bookmarks") + " from " + u.browsers.join(", ")
                                   : "No browser bookmarks found"
        if (item === "wallpaper")
            return u.wallpaper ? "Your Windows desktop background, set as your Klevix wallpaper" : "Not found"
        const info = u.items[item]
        if (!info) return MigrateState.scanning ? "Counting…" : "Not found"
        if (info.files === 0) return "Empty"
        return plural(info.files, "file", "files") + " · " + bytes(info.bytes)
    }
    function openFolder(path) {
        if (path && path.length) Desktop.openUrl("file://" + encodeURI(path))
    }
    function driveName(source) {
        const d = MigrateState.driveOf(source)
        if (!d) return source
        if (d.folder) return d.label.length ? d.label : d.source
        return d.label.length ? d.label + " (" + d.device + ")" : d.device
    }

    FolderDialog {
        id: folderDialog
        title: "Choose a backup or USB drive folder"
        onAccepted: {
            let path = decodeURIComponent(selectedFolder.toString())
            if (path.startsWith("file://")) path = path.slice(7)
            MigrateState.scanFolder(path)
        }
    }

    PageIntro {
        iconName: "document-import-symbolic"
        title: "Bring your files from Windows"
        text: "Copy your documents, pictures, music, videos, browser bookmarks and wallpaper from a Windows drive, a backup or a USB drive. Windows is only read, never changed, and nothing you already have here is replaced."
        actionText: MigrateState.adminScanned ? "Look again" : "Look on this computer"
        actionIcon: "drive-harddisk-symbolic"
        actionBusy: MigrateState.scanning && MigrateState.scanAsAdmin
        actionEnabled: !page.busy && MigrateState.available
        onAction: MigrateState.scan(true)
    }

    Banner {
        visible: MigrateState.scanError.length > 0
        tone: "warning"
        title: "Something went wrong"
        text: MigrateState.scanError
        Layout.fillWidth: true
    }

    // ---- Progress, while copying, and the result -------------------------------
    Card {
        visible: MigrateState.phase !== "idle"
        Layout.fillWidth: true
        implicitWidth: 320
        implicitHeight: progressColumn.implicitHeight + padding * 2
        padding: 22
        border.color: MigrateState.phase === "copying" ? Theme.accentLine : Theme.line

        ColumnLayout {
            id: progressColumn
            width: parent.width
            spacing: 10

            RowLayout {
                spacing: 14
                Layout.fillWidth: true
                Rectangle {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    radius: 12
                    color: MigrateState.phase === "done" ? Theme.wash(Theme.good, 0.16)
                         : MigrateState.phase === "failed" ? Theme.wash(Theme.bad, 0.16) : Theme.accentSoft
                    KIcon {
                        anchors.centerIn: parent
                        name: MigrateState.phase === "done" ? "emblem-ok-symbolic"
                            : MigrateState.phase === "failed" ? "state-warning-symbolic" : "edit-copy-symbolic"
                        size: 20
                        color: MigrateState.phase === "done" ? Theme.good
                             : MigrateState.phase === "failed" ? Theme.bad : Theme.accent
                    }
                }
                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true
                    Text {
                        text: MigrateState.phase === "copying" ? (MigrateState.cancelling ? "Stopping…" : "Copying " + MigrateState.copyName + "'s files…")
                            : MigrateState.phase === "done" ? "Your files are here"
                            : MigrateState.phase === "cancelled" ? "Copy stopped" : "The copy didn't finish"
                        color: Theme.text
                        font.family: Theme.display
                        font.pixelSize: Theme.titleSmall
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                        Accessible.role: Accessible.Heading
                        Accessible.name: text
                    }
                    Text {
                        text: {
                            if (MigrateState.phase === "copying") {
                                if (MigrateState.filesTotal <= 0) return MigrateState.step
                                return MigrateState.filesDone.toLocaleString(Qt.locale(), "f", 0) + " of "
                                    + page.plural(MigrateState.filesTotal, "file", "files") + " · "
                                    + page.bytes(MigrateState.bytesDone) + " of " + page.bytes(MigrateState.bytesTotal)
                            }
                            return MigrateState.resultText
                        }
                        color: Theme.textMuted
                        font.pixelSize: Theme.textBody
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
                KButton {
                    visible: MigrateState.phase === "copying"
                    kind: "danger"
                    text: "Cancel"
                    iconName: "process-stop-symbolic"
                    enabled: !MigrateState.cancelling
                    onClicked: MigrateState.cancel()
                }
                KButton {
                    visible: MigrateState.phase !== "copying"
                    kind: "ghost"
                    text: MigrateState.phase === "done" ? "Done" : "Close"
                    onClicked: MigrateState.reset()
                }
            }

            ColumnLayout {
                visible: MigrateState.phase === "copying"
                spacing: 8
                Layout.fillWidth: true
                Layout.topMargin: 4
                Bar {
                    value: MigrateState.fraction
                    indeterminate: MigrateState.filesTotal <= 0
                    tone: Theme.accent
                    implicitHeight: 8
                    Layout.fillWidth: true
                    Accessible.name: "Copy progress"
                }
                RowLayout {
                    spacing: 12
                    Layout.fillWidth: true
                    Text {
                        text: MigrateState.current
                        color: Theme.textFaint
                        font.pixelSize: Theme.textBody - 1
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }
                    Text {
                        text: MigrateState.etaText
                        color: Theme.textMuted
                        font.pixelSize: Theme.textBody - 1
                        font.features: { "tnum": 1 }
                    }
                }
                Text {
                    text: "You can close this window: the copy carries on. Copying again later picks up where it stopped."
                    color: Theme.textFaint
                    font.pixelSize: Theme.textBody - 1
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }

            // Done: where everything went.
            Flow {
                visible: MigrateState.phase === "done"
                spacing: 8
                Layout.fillWidth: true
                Layout.topMargin: 4
                Repeater {
                    model: [
                        { key: "documents", text: "Open Documents" },
                        { key: "pictures", text: "Open Pictures" },
                        { key: "desktop", text: "Open Desktop" },
                        { key: "downloads", text: "Open Downloads" },
                        { key: "music", text: "Open Music" },
                        { key: "videos", text: "Open Videos" },
                        { key: "bookmarks", text: "Open bookmarks" }
                    ]
                    delegate: KButton {
                        required property var modelData
                        visible: !!MigrateState.folders[modelData.key]
                        text: modelData.text
                        iconName: "folder-open-symbolic"
                        onClicked: page.openFolder(MigrateState.folders[modelData.key])
                    }
                }
            }

            Text {
                visible: MigrateState.phase === "done" && !!MigrateState.folders.bookmarks
                text: "To use your bookmarks, open your browser's bookmark manager and import the file from Documents › Imported bookmarks."
                color: Theme.textMuted
                font.pixelSize: Theme.textBody - 1
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            Text {
                visible: MigrateState.phase !== "copying" && (MigrateState.problemCount > 0 || MigrateState.onlineOnly > 0)
                text: {
                    let parts = []
                    if (MigrateState.problemCount > 0)
                        parts.push(page.plural(MigrateState.problemCount, "file", "files") + " couldn't be read and were left out"
                                   + (MigrateState.problems.length ? ": " + MigrateState.problems.slice(0, 5).join(", ")
                                      + (MigrateState.problemCount > 5 ? "…" : "") : "") + ".")
                    if (MigrateState.onlineOnly > 0)
                        parts.push(page.plural(MigrateState.onlineOnly, "file is", "files are")
                                   + " only in OneDrive, not on this drive. Download them from OneDrive on the web.")
                    return parts.join(" ")
                }
                color: Theme.warning
                font.pixelSize: Theme.textBody - 1
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
    }

    // ---- Where from -------------------------------------------------------------
    SectionLabel { text: "Copy from" }

    Card {
        Layout.fillWidth: true
        implicitWidth: 320
        implicitHeight: sourceColumn.implicitHeight + padding * 2
        padding: 4

        ColumnLayout {
            id: sourceColumn
            width: parent.width
            spacing: 0

            // Nothing found (yet)
            RowLayout {
                visible: MigrateState.users.length === 0 && page.otherDrives.length === 0
                spacing: 14
                Layout.fillWidth: true
                Layout.margins: 16
                Spinner { visible: MigrateState.scanning; size: 18 }
                KIcon {
                    visible: !MigrateState.scanning
                    name: "drive-harddisk-symbolic"
                    size: 20
                    color: Theme.textFaint
                }
                Text {
                    text: MigrateState.scanning ? "Looking for Windows drives…"
                        : MigrateState.adminScanned ? "No Windows drive with user folders was found on this computer. Choose a backup or USB drive folder instead."
                        : "No Windows drive is open yet. Look on this computer to find one, or choose a backup or USB drive folder."
                    color: Theme.textMuted
                    font.pixelSize: Theme.textBody
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }

            // One row per Windows user (or backup folder)
            Repeater {
                model: MigrateState.users
                delegate: Rectangle {
                    id: userRow
                    required property var modelData
                    readonly property bool selected: MigrateState.selectedKey === modelData.key
                    Layout.fillWidth: true
                    implicitHeight: 64
                    radius: Theme.radiusSmall
                    color: selected ? Theme.accentSoft : userMouse.containsMouse ? Theme.surfaceHover : "transparent"
                    border.width: activeFocus ? 2 : selected ? 1 : 0
                    border.color: activeFocus ? Theme.accent : Theme.accentLine
                    activeFocusOnTab: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData.name
                    Accessible.checked: selected
                    Keys.onSpacePressed: if (!page.busy) MigrateState.selectedKey = modelData.key
                    Keys.onReturnPressed: if (!page.busy) MigrateState.selectedKey = modelData.key

                    MouseArea {
                        id: userMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !MigrateState.copying
                        cursorShape: Qt.PointingHandCursor
                        onClicked: MigrateState.selectedKey = userRow.modelData.key
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 16
                        spacing: 14
                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: 18
                            color: userRow.selected ? Theme.accent : Theme.surfaceRaised
                            Text {
                                anchors.centerIn: parent
                                text: userRow.modelData.name.length ? userRow.modelData.name.charAt(0).toUpperCase() : "?"
                                color: userRow.selected ? Theme.onAccent : Theme.text
                                font.family: Theme.display
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                            }
                        }
                        ColumnLayout {
                            spacing: 2
                            Layout.fillWidth: true
                            Text {
                                text: userRow.modelData.name
                                color: Theme.text
                                font.pixelSize: Theme.textBody + 1
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: {
                                    const where = page.driveName(userRow.modelData.source)
                                    const files = MigrateState.userFiles(userRow.modelData)
                                    return (files > 0 ? page.plural(files, "file", "files") + " · "
                                                        + page.bytes(MigrateState.userBytes(userRow.modelData)) + " · " : "")
                                         + "on " + where
                                }
                                color: Theme.textMuted
                                font.pixelSize: Theme.textBody - 1
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }
                        }
                        KIcon {
                            visible: userRow.selected
                            name: "emblem-ok-symbolic"
                            size: 18
                            color: Theme.accent
                        }
                    }
                }
            }

            // Drives that need something first
            Repeater {
                model: page.otherDrives
                delegate: Item {
                    id: driveRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: Math.max(60, driveText.implicitHeight + 24)
                    RowLayout {
                        id: driveText
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 14
                        KIcon {
                            name: driveRow.modelData.state === "locked" ? "object-locked-symbolic" : "drive-harddisk-symbolic"
                            size: 20
                            color: driveRow.modelData.state === "locked" || driveRow.modelData.state === "cannot-open"
                                   ? Theme.warning : Theme.textMuted
                        }
                        ColumnLayout {
                            spacing: 2
                            Layout.fillWidth: true
                            Text {
                                text: (driveRow.modelData.label.length ? driveRow.modelData.label : "Windows drive")
                                      + (driveRow.modelData.size > 0 ? " · " + page.bytes(driveRow.modelData.size) : "")
                                color: Theme.text
                                font.pixelSize: Theme.textBody + 1
                                font.weight: Font.Medium
                                Layout.fillWidth: true
                            }
                            Text {
                                text: driveRow.modelData.state === "needs-admin"
                                      ? "Not open yet. Look on this computer to see what's on it."
                                      : driveRow.modelData.message
                                color: Theme.textMuted
                                font.pixelSize: Theme.textBody - 1
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                        Badge {
                            text: driveRow.modelData.state === "locked" ? "Locked"
                                : driveRow.modelData.state === "needs-admin" ? "Not open" : "Not available"
                            tone: driveRow.modelData.state === "needs-admin" ? "neutral" : "warning"
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                implicitHeight: 1
                color: Theme.line
            }

            RowLayout {
                spacing: 14
                Layout.fillWidth: true
                Layout.margins: 16
                KIcon {
                    name: "media-removable-symbolic"
                    size: 20
                    color: Theme.textMuted
                }
                Text {
                    text: "Copying from a backup or a USB drive? Choose its folder."
                    color: Theme.textMuted
                    font.pixelSize: Theme.textBody
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                KButton {
                    text: "Choose a folder…"
                    iconName: "folder-open-symbolic"
                    enabled: !page.busy && MigrateState.available
                    onClicked: folderDialog.open()
                }
            }
        }
    }

    // ---- What to bring ------------------------------------------------------------
    SectionLabel {
        visible: page.user !== null
        text: "What to bring"
    }

    RowGroup {
        visible: page.user !== null

        Repeater {
            model: MigrateState.folderItems
            delegate: SettingRow {
                required property var modelData
                title: modelData.label
                description: page.itemSummary(modelData.key)
                iconName: modelData.icon
                KSwitch {
                    checked: MigrateState.isChosen(modelData.key)
                    enabled: MigrateState.canCopy(modelData.key) && !MigrateState.copying
                    Accessible.name: modelData.label
                    onToggled: {
                        MigrateState.choose(modelData.key, checked)
                        checked = Qt.binding(() => MigrateState.isChosen(modelData.key))
                    }
                }
            }
        }
        SettingRow {
            title: "Browser bookmarks"
            description: page.itemSummary("bookmarks")
            iconName: "bookmarks-symbolic"
            KSwitch {
                checked: MigrateState.isChosen("bookmarks")
                enabled: MigrateState.canCopy("bookmarks") && !MigrateState.copying
                Accessible.name: "Browser bookmarks"
                onToggled: {
                    MigrateState.choose("bookmarks", checked)
                    checked = Qt.binding(() => MigrateState.isChosen("bookmarks"))
                }
            }
        }
        SettingRow {
            title: "Wallpaper"
            description: page.itemSummary("wallpaper")
            iconName: "draw-brush-symbolic"
            last: true
            KSwitch {
                checked: MigrateState.isChosen("wallpaper")
                enabled: MigrateState.canCopy("wallpaper") && !MigrateState.copying
                Accessible.name: "Wallpaper"
                onToggled: {
                    MigrateState.choose("wallpaper", checked)
                    checked = Qt.binding(() => MigrateState.isChosen("wallpaper"))
                }
            }
        }
    }

    // ---- Start --------------------------------------------------------------------
    Card {
        visible: page.user !== null
        Layout.fillWidth: true
        implicitWidth: 320
        implicitHeight: startRow.implicitHeight + padding * 2
        padding: 20

        RowLayout {
            id: startRow
            width: parent.width
            spacing: 16
            ColumnLayout {
                spacing: 2
                Layout.fillWidth: true
                Text {
                    text: MigrateState.chosenItems.length === 0 ? "Choose what to bring"
                        : MigrateState.chosenFiles > 0 ? page.plural(MigrateState.chosenFiles, "file", "files") + " · " + page.bytes(MigrateState.chosenBytes)
                        : "Ready"
                    color: Theme.text
                    font.pixelSize: Theme.textLarge
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
                Text {
                    text: "Into your own folders here. Files you already have stay as they are; a different file with the same name is kept as “name (2)”."
                    color: Theme.textMuted
                    font.pixelSize: Theme.textBody - 1
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
            KButton {
                kind: "primary"
                text: "Start copying"
                iconName: "edit-copy-symbolic"
                implicitHeight: 42
                leftPadding: 24
                rightPadding: 24
                busy: MigrateState.copying
                enabled: !page.busy && MigrateState.chosenItems.length > 0
                onClicked: MigrateState.startCopy()
            }
        }
    }

    Text {
        text: "Nothing is sent anywhere: everything is copied on this computer."
        color: Theme.textFaint
        font.pixelSize: Theme.textBody - 1
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
        Layout.topMargin: 4
    }
}
