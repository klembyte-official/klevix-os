// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The right-click menu of a folder tab: for the selected items, for the
// empty space of the folder, and their trash variants. "Open with…" opens a
// second menu with the apps for that kind of file.

import QtQuick
import QtQuick.Controls.Basic
import org.klevix.ui

Item {
    id: root

    property Item tab
    property var paths: []
    property var apps: []
    readonly property bool onItems: paths.length > 0
    readonly property bool trash: !!tab && tab.isTrash
    readonly property bool single: paths.length === 1
    readonly property bool singleDir: single && Explorer.isDir(paths[0])
    readonly property bool singleFile: single && !singleDir

    // Pop up for the selection (or the folder itself when nothing is selected).
    function show() {
        paths = tab.model.selectedPaths()
        menu.popup()
    }
    function showAt(x, y) {
        paths = tab.model.selectedPaths()
        menu.popup(tab, x, y)
    }
    function close() {
        menu.close()
        openWith.close()
    }

    component Sep: MenuSeparator {
        property bool shown: true
        visible: shown
        height: shown ? implicitHeight : 0
        topPadding: 4
        bottomPadding: 4
        contentItem: Rectangle {
            implicitHeight: 1
            color: Theme.line
        }
    }

    KMenu {
        id: menu

        // Selected items
        KMenuItem {
            text: "Open"
            iconName: "document-open-symbolic"
            shortcutText: "Enter"
            visible: root.onItems && !root.trash
            onTriggered: root.tab.openSelection()
        }
        KMenuItem {
            text: "Open in new tab"
            iconName: "tab-new-symbolic"
            visible: root.singleDir && !root.trash
            onTriggered: root.tab.openInNewTab(root.paths[0])
        }
        KMenuItem {
            text: "Open with…"
            iconName: "system-run-symbolic"
            visible: root.singleFile && !root.trash
            onTriggered: {
                root.apps = Explorer.appsFor(root.paths[0])
                if (root.apps.length) openWith.popup()
                else Notifier.show("No app on this PC opens this kind of file.", "warning")
            }
        }
        KMenuItem {
            text: "Restore"
            iconName: "edit-undo-symbolic"
            visible: root.onItems && root.trash
            onTriggered: FileOperations.restore(root.paths)
        }
        Sep { shown: root.onItems && !root.trash }
        KMenuItem {
            text: "Cut"
            iconName: "edit-cut-symbolic"
            shortcutText: "Ctrl+X"
            visible: root.onItems && !root.trash
            onTriggered: root.tab.cutSelection()
        }
        KMenuItem {
            text: "Copy"
            iconName: "edit-copy-symbolic"
            shortcutText: "Ctrl+C"
            visible: root.onItems && !root.trash
            onTriggered: root.tab.copySelection()
        }
        KMenuItem {
            text: "Rename"
            iconName: "edit-rename-symbolic"
            shortcutText: "F2"
            visible: root.single && !root.trash
            onTriggered: root.tab.startRename()
        }
        KMenuItem {
            text: "Move to trash"
            iconName: "user-trash-symbolic"
            shortcutText: "Delete"
            visible: root.onItems && !root.trash
            onTriggered: root.tab.trashSelection()
        }
        KMenuItem {
            text: "Delete permanently"
            iconName: "edit-delete-symbolic"
            shortcutText: root.trash ? "Delete" : "Shift+Delete"
            danger: true
            visible: root.onItems
            onTriggered: root.tab.confirmDelete(root.paths)
        }
        Sep { shown: root.onItems }
        KMenuItem {
            text: root.paths.length > 1 ? "Copy paths" : "Copy path"
            iconName: "edit-copy-path-symbolic"
            visible: root.onItems && !root.trash
            onTriggered: root.tab.copyPaths(root.paths)
        }
        KMenuItem {
            text: "Open terminal here"
            iconName: "utilities-terminal-symbolic"
            visible: root.singleDir && !root.trash
            onTriggered: Explorer.openTerminal(root.paths[0])
        }
        KMenuItem {
            text: "Properties"
            iconName: "document-properties-symbolic"
            shortcutText: "Alt+Enter"
            visible: root.onItems
            onTriggered: root.tab.showProperties(root.paths)
        }

        // The folder itself (empty space)
        KMenuItem {
            text: "New folder"
            iconName: "folder-new-symbolic"
            shortcutText: "Ctrl+Shift+N"
            visible: !root.onItems && !root.trash
            onTriggered: root.tab.newFolder()
        }
        KMenuItem {
            text: "New text file"
            iconName: "document-new-symbolic"
            visible: !root.onItems && !root.trash
            onTriggered: root.tab.newTextFile()
        }
        KMenuItem {
            text: "Paste"
            iconName: "edit-paste-symbolic"
            shortcutText: "Ctrl+V"
            enabled: FileClipboard.canPaste
            visible: !root.onItems && !root.trash
            onTriggered: root.tab.paste()
        }
        KMenuItem {
            text: "Empty trash"
            iconName: "trash-empty-symbolic"
            danger: true
            enabled: !!root.tab && root.tab.model.count > 0
            visible: !root.onItems && root.trash
            onTriggered: root.tab.confirmEmptyTrash()
        }
        Sep { shown: !root.onItems }
        KMenuItem {
            text: "Select all"
            iconName: "edit-select-all-symbolic"
            shortcutText: "Ctrl+A"
            visible: !root.onItems
            onTriggered: root.tab.model.selectAll()
        }
        KMenuItem {
            text: Prefs.showHidden ? "Hide hidden files" : "Show hidden files"
            iconName: "view-hidden-symbolic"
            shortcutText: "Ctrl+H"
            visible: !root.onItems && !root.trash
            onTriggered: Prefs.showHidden = !Prefs.showHidden
        }
        Sep { shown: !root.onItems && !root.trash }
        KMenuItem {
            text: "Open terminal here"
            iconName: "utilities-terminal-symbolic"
            visible: !root.onItems && !root.trash
            onTriggered: Explorer.openTerminal(root.tab.path)
        }
        KMenuItem {
            text: "Properties"
            iconName: "document-properties-symbolic"
            visible: !root.onItems && !root.trash
            onTriggered: root.tab.showProperties([root.tab.path])
        }
    }

    KMenu {
        id: openWith
        Instantiator {
            model: root.apps
            delegate: KMenuItem {
                required property var modelData
                text: modelData.name + (modelData.isDefault ? "  (default)" : "")
                iconSource: modelData.icon
                onTriggered: Explorer.openWith(modelData.id, root.paths)
            }
            onObjectAdded: (index, object) => openWith.insertItem(index, object)
            onObjectRemoved: (index, object) => openWith.removeItem(object)
        }
    }
}
