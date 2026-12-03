// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Klevix Explorer: one window with tabs. The sidebar holds your folders,
// the drives and the trash; the address bar, search, commands and the
// folder view sit beside it. Every start opens a new window like this one
// (in the same process), with the paths it was given.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import org.klevix.ui

AppWindow {
    id: window

    // Paths or URLs to open (one tab each; a file opens its folder with it selected).
    property var startArguments: []
    property int currentIndex: 0
    property Item currentTab: null
    onCurrentIndexChanged: syncTab()
    function syncTab() { currentTab = tabRepeater.itemAt(currentIndex) }

    title: currentTab ? currentTab.title + " – Klevix Explorer" : "Klevix Explorer"
    minimumWidth: 640
    minimumHeight: 420
    // Views for --page and the build's screenshots.
    pageKeys: ["home", "documents", "pictures", "quicklook", "menu", "properties", "list-view", "search", "trash"]

    onCurrentPageChanged: showPage(currentPage)

    ListModel { id: tabs }

    Component.onCompleted: {
        for (const arg of startArguments) {
            if (arg.startsWith("trash:")) addTab("trash:/", "")
            else if (Explorer.isDir(arg)) addTab(arg, "")
            else if (Explorer.exists(arg)) addTab(Explorer.parentPath(arg), arg)
        }
        if (tabs.count === 0) addTab(Places.home, "")
        currentIndex = 0
        if (currentPage.length) showPage(currentPage)
    }

    // ---- Tabs --------------------------------------------------------------

    function addTab(path, select) {
        const at = tabs.count === 0 ? 0 : currentIndex + 1
        tabs.insert(at, { startPath: path, selectPath: select || "", title: Places.displayName(path), icon: Places.iconFor(path) })
        currentIndex = at
    }
    function closeTab(i) {
        if (tabs.count <= 1) { window.close(); return }
        tabs.remove(i)
        if (currentIndex >= tabs.count) currentIndex = tabs.count - 1
        else if (i < currentIndex) currentIndex--
        focusView()
    }
    function focusView() {
        Qt.callLater(() => { if (window.currentTab) window.currentTab.forceActiveFocus() })
    }
    function go(path) {
        if (!currentTab) return
        currentTab.navigate(path)
        focusView()
    }
    function placePath(key) {
        for (const f of Places.folders) if (f.key === key) return f.path
        return Places.home
    }

    // ---- Pages (--page, screenshots) ---------------------------------------

    function showPage(key) {
        if (!currentTab || !key.length) return
        quickLook.close()
        properties.close()
        currentTab.closeMenus()
        const tab = currentTab
        switch (key) {
        case "home": tab.navigate(Places.home); break
        case "trash": tab.navigate("trash:/"); break
        case "list-view":
            Prefs.viewMode = "list"
            tab.navigate(placePath("documents"))
            break
        case "search":
            Prefs.viewMode = "list"
            tab.navigate(Places.home)
            tab.query = "report"
            tab.runSearch()
            break
        case "quicklook":
            tab.navigate(placePath("pictures"))
            afterLoad(() => { tab.selectFirstFile(); quickLook.showFor(tab) })
            break
        case "menu":
            tab.navigate(placePath("documents"))
            afterLoad(() => { tab.selectFirstFile(); tab.showMenuAt(Math.min(tab.width - 260, 360), 150) })
            break
        case "properties":
            tab.navigate(placePath("documents"))
            afterLoad(() => { tab.selectFirstFile(); properties.show(tab.model.selectedPaths()) })
            break
        default:
            tab.navigate(placePath(key))
        }
        focusView()
    }
    // Run once the folder on screen has been read.
    function afterLoad(fn) { loadWait.fn = fn; loadWait.restart() }
    Timer {
        id: loadWait
        property var fn: null
        interval: 150
        onTriggered: {
            if (window.currentTab && window.currentTab.model.loading) { restart(); return }
            if (fn) fn()
            fn = null
        }
    }

    // ---- Shortcuts ---------------------------------------------------------

    Shortcut { sequence: "Ctrl+T"; onActivated: window.addTab(window.currentTab ? window.currentTab.path : Places.home, "") }
    Shortcut { sequence: "Ctrl+W"; onActivated: window.closeTab(window.currentIndex) }
    Shortcut { sequence: "Ctrl+Tab"; onActivated: window.currentIndex = (window.currentIndex + 1) % tabs.count }
    Shortcut { sequence: "Ctrl+Shift+Tab"; onActivated: window.currentIndex = (window.currentIndex + tabs.count - 1) % tabs.count }
    Shortcut { sequence: "Ctrl+N"; onActivated: window.newWindow() }
    Shortcut { sequence: "Ctrl+L"; onActivated: pathBar.edit() }
    Shortcut { sequences: ["Ctrl+F", "F3"]; onActivated: { search.forceActiveFocus(); search.selectAll() } }
    Shortcut { sequence: "F5"; onActivated: if (window.currentTab) window.currentTab.model.reload() }
    Shortcut { sequence: "Ctrl+H"; onActivated: Prefs.showHidden = !Prefs.showHidden }
    Shortcut { sequence: "Alt+Left"; onActivated: if (window.currentTab) window.currentTab.goBack() }
    Shortcut { sequence: "Alt+Right"; onActivated: if (window.currentTab) window.currentTab.goForward() }
    Shortcut { sequence: "Alt+Up"; onActivated: if (window.currentTab) window.currentTab.goUp() }
    Shortcut { sequence: "Ctrl+Shift+N"; onActivated: if (window.currentTab) window.currentTab.newFolder() }

    function newWindow() {
        if (typeof klevixWindows !== "undefined")
            klevixWindows.open([currentTab ? currentTab.path : Places.home])
    }

    // ---- Notices -----------------------------------------------------------

    Connections {
        target: FileOperations
        function onFinished(message, ok, created) {
            if (!window.active && Qt.application.state === Qt.ApplicationActive) return
            Notifier.show(message, ok ? "good" : "warning")
            // Select what arrived in the folder on screen.
            const tab = window.currentTab
            if (tab && created.length && created.every(p => Explorer.parentPath(p) === tab.path))
                tab.model.selectPaths(created)
        }
        function onFailed(message) { if (window.active) Notifier.show(message, "bad") }
    }
    Connections {
        target: Places
        function onEjectFinished(ok, message) { if (window.active) Notifier.show(message, ok ? "good" : "bad") }
    }

    // ---- Layout ------------------------------------------------------------

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Sidebar {
            id: sidebar
            Layout.preferredWidth: Prefs.sidebarWidth
            Layout.fillHeight: true
            currentPath: window.currentTab ? window.currentTab.path : ""
            tab: window.currentTab
            onOpen: path => window.go(path)
            onOpenInNewTab: path => window.addTab(path, "")

            // Drag the edge to resize.
            MouseArea {
                width: 8
                height: parent.height
                anchors.right: parent.right
                anchors.rightMargin: -4
                cursorShape: Qt.SplitHCursor
                property real startX: 0
                property int startWidth: 0
                onPressed: event => { startX = mapToItem(null, event.x, 0).x; startWidth = Prefs.sidebarWidth }
                onPositionChanged: event => {
                    const w = startWidth + mapToItem(null, event.x, 0).x - startX
                    Prefs.sidebarWidth = Math.round(Math.max(180, Math.min(420, w)))
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            TabStrip {
                id: tabStrip
                Layout.fillWidth: true
                Layout.topMargin: 8
                model: tabs
                currentIndex: window.currentIndex
                onActivated: index => { window.currentIndex = index; window.focusView() }
                onCloseRequested: index => window.closeTab(index)
                onNewTab: window.addTab(window.currentTab ? window.currentTab.path : Places.home, "")
            }

            Rectangle {
                id: panel
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.rightMargin: 8
                Layout.bottomMargin: 8
                radius: Theme.radius
                color: Theme.lite ? Theme.surface : Theme.wash(Theme.surface, Theme.dark ? 0.72 : 0.85)
                border.width: 1
                border.color: Theme.line
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Address row
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.margins: 10
                        Layout.bottomMargin: 6
                        spacing: 4

                        ToolIcon {
                            iconName: "go-previous-symbolic"
                            tip: "Back (Alt+Left)"
                            enabled: !!window.currentTab && window.currentTab.backStack.length > 0
                            onClicked: window.currentTab.goBack()
                        }
                        ToolIcon {
                            iconName: "go-next-symbolic"
                            tip: "Forward (Alt+Right)"
                            enabled: !!window.currentTab && window.currentTab.forwardStack.length > 0
                            onClicked: window.currentTab.goForward()
                        }
                        ToolIcon {
                            iconName: "go-up-symbolic"
                            tip: "Up (Backspace)"
                            enabled: !!window.currentTab && window.currentTab.canGoUp
                            onClicked: window.currentTab.goUp()
                        }
                        ToolIcon {
                            iconName: "view-refresh-symbolic"
                            tip: "Reload (F5)"
                            onClicked: window.currentTab.model.reload()
                        }
                        PathBar {
                            id: pathBar
                            Layout.fillWidth: true
                            Layout.leftMargin: 6
                            path: window.currentTab ? window.currentTab.path : ""
                            iconName: window.currentTab ? window.currentTab.iconName : "folder-symbolic"
                            onNavigate: path => {
                                const target = Explorer.resolveFolder(path, window.currentTab.path)
                                if (target.length) window.go(target)
                                else Notifier.show("There is no folder “" + path + "”.", "warning")
                                window.focusView()
                            }
                            onDragOnCrumb: (drag, path) => window.currentTab.dragEntered(drag, path)
                            onDropOnCrumb: (drop, path) => window.currentTab.dropInto(drop, path)
                        }
                        KTextField {
                            id: search
                            Layout.preferredWidth: Math.min(280, window.width / 4)
                            Layout.leftMargin: 6
                            implicitHeight: 36
                            iconName: "edit-find-symbolic"
                            enabled: !!window.currentTab && !window.currentTab.isTrash
                            placeholderText: window.currentTab ? "Search " + Places.displayName(window.currentTab.path) : "Search"
                            text: window.currentTab ? window.currentTab.query : ""
                            onTextEdited: if (window.currentTab) window.currentTab.query = text
                            Keys.onReturnPressed: window.currentTab.runSearch()
                            Keys.onEnterPressed: window.currentTab.runSearch()
                            Keys.onDownPressed: window.focusView()
                            Keys.onEscapePressed: {
                                if (window.currentTab) window.currentTab.query = ""
                                window.focusView()
                            }
                        }
                    }

                    // Command row
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        Layout.bottomMargin: 8
                        spacing: 2

                        readonly property bool inTrash: !!window.currentTab && window.currentTab.isTrash
                        readonly property int selected: window.currentTab ? window.currentTab.model.selectedCount : 0

                        ToolIcon {
                            id: newButton
                            visible: !parent.inTrash
                            text: "New"
                            iconName: "list-add-symbolic"
                            tip: "New folder or file"
                            enabled: !!window.currentTab && !window.currentTab.model.searchMode
                            onClicked: newMenu.popup(newButton, 0, newButton.height + 4)
                            KMenu {
                                id: newMenu
                                KMenuItem {
                                    text: "Folder"
                                    iconName: "folder-new-symbolic"
                                    shortcutText: "Ctrl+Shift+N"
                                    onTriggered: window.currentTab.newFolder()
                                }
                                KMenuItem {
                                    text: "Text file"
                                    iconName: "document-new-symbolic"
                                    onTriggered: window.currentTab.newTextFile()
                                }
                            }
                        }
                        Rectangle { visible: !parent.inTrash; Layout.preferredWidth: 1; Layout.preferredHeight: 20; Layout.leftMargin: 6; Layout.rightMargin: 6; color: Theme.line }
                        ToolIcon {
                            visible: !parent.inTrash
                            iconName: "edit-cut-symbolic"
                            tip: "Cut (Ctrl+X)"
                            enabled: parent.selected > 0
                            onClicked: window.currentTab.cutSelection()
                        }
                        ToolIcon {
                            visible: !parent.inTrash
                            iconName: "edit-copy-symbolic"
                            tip: "Copy (Ctrl+C)"
                            enabled: parent.selected > 0
                            onClicked: window.currentTab.copySelection()
                        }
                        ToolIcon {
                            visible: !parent.inTrash
                            iconName: "edit-paste-symbolic"
                            tip: "Paste (Ctrl+V)"
                            enabled: FileClipboard.canPaste && !!window.currentTab && !window.currentTab.model.searchMode
                            onClicked: window.currentTab.paste()
                        }
                        ToolIcon {
                            visible: !parent.inTrash
                            iconName: "edit-rename-symbolic"
                            tip: "Rename (F2)"
                            enabled: parent.selected === 1
                            onClicked: window.currentTab.startRename()
                        }
                        ToolIcon {
                            visible: !parent.inTrash
                            iconName: "user-trash-symbolic"
                            tip: "Move to trash (Delete)"
                            enabled: parent.selected > 0
                            onClicked: window.currentTab.trashSelection()
                        }
                        ToolIcon {
                            visible: parent.inTrash
                            text: "Restore"
                            iconName: "edit-undo-symbolic"
                            tip: "Put the selected items back where they were"
                            enabled: parent.selected > 0
                            onClicked: window.currentTab.restoreSelection()
                        }
                        ToolIcon {
                            visible: parent.inTrash
                            text: "Delete"
                            iconName: "edit-delete-symbolic"
                            tip: "Delete the selected items permanently"
                            enabled: parent.selected > 0
                            onClicked: window.currentTab.deleteSelection()
                        }
                        ToolIcon {
                            visible: parent.inTrash
                            text: "Empty trash"
                            iconName: "trash-empty-symbolic"
                            enabled: !!window.currentTab && window.currentTab.model.count > 0
                            onClicked: emptyConfirm.open()
                        }

                        Item { Layout.fillWidth: true }

                        ToolIcon {
                            id: sortButton
                            text: "Sort"
                            iconName: "view-sort-symbolic"
                            tip: "Sort by"
                            onClicked: sortMenu.popup(sortButton, 0, sortButton.height + 4)
                            KMenu {
                                id: sortMenu
                                implicitWidth: 200
                                KMenuItem {
                                    text: "Name"
                                    iconName: Prefs.sortKey === "name" ? "checkmark-symbolic" : ""
                                    onTriggered: Prefs.sortKey = "name"
                                }
                                KMenuItem {
                                    text: "Date modified"
                                    iconName: Prefs.sortKey === "modified" ? "checkmark-symbolic" : ""
                                    onTriggered: Prefs.sortKey = "modified"
                                }
                                KMenuItem {
                                    text: "Type"
                                    iconName: Prefs.sortKey === "type" ? "checkmark-symbolic" : ""
                                    onTriggered: Prefs.sortKey = "type"
                                }
                                KMenuItem {
                                    text: "Size"
                                    iconName: Prefs.sortKey === "size" ? "checkmark-symbolic" : ""
                                    onTriggered: Prefs.sortKey = "size"
                                }
                                MenuSeparator {
                                    contentItem: Rectangle { implicitHeight: 1; color: Theme.line }
                                }
                                KMenuItem {
                                    text: "Ascending"
                                    iconName: !Prefs.sortDescending ? "checkmark-symbolic" : ""
                                    onTriggered: Prefs.sortDescending = false
                                }
                                KMenuItem {
                                    text: "Descending"
                                    iconName: Prefs.sortDescending ? "checkmark-symbolic" : ""
                                    onTriggered: Prefs.sortDescending = true
                                }
                            }
                        }
                        Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 20; Layout.leftMargin: 6; Layout.rightMargin: 6; color: Theme.line }
                        ToolIcon {
                            iconName: "view-grid-symbolic"
                            tip: "Icons"
                            active: Prefs.viewMode === "grid"
                            onClicked: Prefs.viewMode = "grid"
                        }
                        ToolIcon {
                            iconName: "view-list-details-symbolic"
                            tip: "Details"
                            active: Prefs.viewMode === "list"
                            onClicked: Prefs.viewMode = "list"
                        }
                        ToolIcon {
                            id: moreButton
                            iconName: "view-more-horizontal-symbolic"
                            tip: "More"
                            onClicked: moreMenu.popup(moreButton, moreButton.width - moreMenu.width, moreButton.height + 4)
                            KMenu {
                                id: moreMenu
                                KMenuItem {
                                    text: "Show hidden files"
                                    iconName: Prefs.showHidden ? "checkmark-symbolic" : "view-hidden-symbolic"
                                    shortcutText: "Ctrl+H"
                                    onTriggered: Prefs.showHidden = !Prefs.showHidden
                                }
                                KMenuItem {
                                    text: "Select all"
                                    iconName: "edit-select-all-symbolic"
                                    shortcutText: "Ctrl+A"
                                    onTriggered: window.currentTab.model.selectAll()
                                }
                                KMenuItem {
                                    text: "Open terminal here"
                                    iconName: "utilities-terminal-symbolic"
                                    enabled: !!window.currentTab && !window.currentTab.isTrash
                                    onTriggered: Explorer.openTerminal(window.currentTab.path)
                                }
                                KMenuItem {
                                    text: "New window"
                                    iconName: "window-new-symbolic"
                                    shortcutText: "Ctrl+N"
                                    onTriggered: window.newWindow()
                                }
                                KMenuItem {
                                    text: "Properties"
                                    iconName: "document-properties-symbolic"
                                    shortcutText: "Alt+Enter"
                                    enabled: !!window.currentTab && !window.currentTab.isTrash
                                    onTriggered: properties.show(window.currentTab.selectedOrFolder())
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Theme.line
                    }

                    Item {
                        id: content
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Repeater {
                            id: tabRepeater
                            model: tabs
                            onItemAdded: window.syncTab()
                            onItemRemoved: Qt.callLater(window.syncTab)
                            delegate: FolderTab {
                                id: folderTab
                                required property int index
                                required property string startPath
                                required property string selectPath
                                anchors.fill: parent
                                current: index === window.currentIndex
                                visible: current
                                focus: current
                                Component.onCompleted: {
                                    navigate(startPath)
                                    if (selectPath.length) model.selectPaths([selectPath])
                                }
                                onTitleChanged: tabs.setProperty(index, "title", title)
                                onIconNameChanged: tabs.setProperty(index, "icon", iconName)
                                onOpenInNewTab: path => window.addTab(path, "")
                                onQuickLook: quickLook.showFor(folderTab)
                                onShowProperties: paths => properties.show(paths)
                                onConfirmDelete: paths => { deleteConfirm.paths = paths; deleteConfirm.open() }
                                onConfirmEmptyTrash: emptyConfirm.open()
                            }
                        }

                        OperationCard {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 16
                        }
                        Toast {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 20
                        }
                    }

                    StatusBar {
                        Layout.fillWidth: true
                        tab: window.currentTab
                    }
                }
            }
        }
    }

    // ---- Dialogs -----------------------------------------------------------

    QuickLook {
        id: quickLook
        onClosed: window.focusView()
    }
    PropertiesDialog {
        id: properties
        onClosed: window.focusView()
    }
    ConflictDialog {}

    KDialog {
        id: deleteConfirm
        property var paths: []
        iconName: "edit-delete-symbolic"
        iconTone: Theme.bad
        title: paths.length === 1 ? "Delete “" + Explorer.fileName(paths[0]) + "” permanently?"
                                  : "Delete " + paths.length + " items permanently?"
        message: "They do not go to the trash. This cannot be undone."
        onClosed: window.focusView()
        buttons: [
            KButton { text: "Cancel"; kind: "ghost"; onClicked: deleteConfirm.close() },
            KButton {
                text: "Delete"
                kind: "danger"
                onClicked: { FileOperations.deletePermanently(deleteConfirm.paths); deleteConfirm.close() }
            }
        ]
    }
    KDialog {
        id: emptyConfirm
        iconName: "trash-empty-symbolic"
        iconTone: Theme.bad
        title: "Empty the trash?"
        message: "Everything in the trash is deleted for good, also from connected drives. This cannot be undone."
        onClosed: window.focusView()
        buttons: [
            KButton { text: "Cancel"; kind: "ghost"; onClicked: emptyConfirm.close() },
            KButton {
                text: "Empty trash"
                kind: "danger"
                onClicked: { FileOperations.emptyTrash(); emptyConfirm.close() }
            }
        ]
    }
}
