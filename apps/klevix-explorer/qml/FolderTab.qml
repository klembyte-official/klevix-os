// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// One tab: a folder (or the trash, or search results) in the grid or list
// view, with its history, selection, keyboard, mouse, rubber band and drag
// and drop. The window owns the toolbar and the dialogs; they act on the
// tab on screen through the functions here.

import QtQuick
import QtQuick.Controls.Basic
import org.klevix.ui

FocusScope {
    id: tab

    property string path: ""
    property var backStack: []
    property var forwardStack: []
    property bool current: false
    property string renamingPath: ""
    property string query: ""
    property int currentIndex: -1

    readonly property alias model: folder
    readonly property bool isTrash: folder.isTrash
    readonly property bool listMode: Prefs.viewMode === "list"
    readonly property string title: folder.searchMode ? "Search: " + folder.searchText : Places.displayName(path)
    readonly property string iconName: Places.iconFor(path)
    readonly property bool canGoUp: Explorer.parentPath(path).length > 0 || isTrash
    readonly property var cutSet: {
        const set = {}
        for (const p of FileClipboard.cutPaths) set[p] = true
        return set
    }

    signal openInNewTab(string path)
    signal quickLook()
    signal showProperties(var paths)
    signal confirmDelete(var paths)
    signal confirmEmptyTrash()

    FolderModel {
        id: folder
        path: tab.path
        active: tab.current
        showHidden: Prefs.showHidden
        sortKey: Prefs.sortKey
        sortDescending: Prefs.sortDescending
        onFolderRemoved: {
            // The folder was deleted or its drive unmounted: go to what is left.
            let p = Explorer.parentPath(tab.path)
            while (p.length && !Explorer.isDir(p)) p = Explorer.parentPath(p)
            tab.navigate(p.length ? p : Places.home)
        }
        onItemsAppeared: row => {
            tab.currentIndex = row
            tab.view.positionViewAtIndex(row, GridView.Contain)
        }
    }

    onPathChanged: {
        query = ""
        renamingPath = ""
        currentIndex = -1
    }
    onQueryChanged: {
        if (!query.length) {
            if (folder.searchMode) folder.endSearch()
            folder.filter = ""
        } else if (!folder.searchMode) {
            folder.filter = query
        }
    }

    // ---- Navigation --------------------------------------------------------

    function navigate(p) {
        if (!p || !p.length) return
        if (p === path) { folder.reload(); return }
        if (path.length) backStack = backStack.concat([path])
        forwardStack = []
        path = p
    }
    function goBack() {
        if (!backStack.length) return
        const from = path
        forwardStack = forwardStack.concat([path])
        path = backStack[backStack.length - 1]
        backStack = backStack.slice(0, -1)
        folder.selectPaths([from])
    }
    function goForward() {
        if (!forwardStack.length) return
        backStack = backStack.concat([path])
        path = forwardStack[forwardStack.length - 1]
        forwardStack = forwardStack.slice(0, -1)
    }
    function goUp() {
        if (isTrash) { navigate(Places.home); return }
        const parent = Explorer.parentPath(path)
        if (!parent.length) return
        const from = path
        navigate(parent)
        folder.selectPaths([from])
    }
    function runSearch() {
        if (query.trim().length && !isTrash) folder.search(query)
    }

    // ---- Opening -----------------------------------------------------------

    function activate(index) {
        if (index < 0) return
        const p = folder.pathAt(index)
        if (isTrash) showProperties([p])
        else if (folder.isDirAt(index)) navigate(p)
        else if (!Explorer.open(p)) Notifier.show("No app is set up to open " + folder.nameAt(index) + ".", "warning")
    }
    function openSelection() {
        const paths = folder.selectedPaths()
        if (!paths.length || isTrash) return
        if (paths.length === 1 && Explorer.isDir(paths[0])) { navigate(paths[0]); return }
        for (const p of paths.slice(0, 20)) {
            if (Explorer.isDir(p)) openInNewTab(p)
            else Explorer.open(p)
        }
    }

    // ---- File actions ------------------------------------------------------

    function copySelection() {
        const paths = folder.selectedPaths()
        if (paths.length && !isTrash) FileClipboard.copy(paths)
    }
    function cutSelection() {
        const paths = folder.selectedPaths()
        if (paths.length && !isTrash) FileClipboard.cut(paths)
    }
    function paste() {
        if (!isTrash && !folder.searchMode && FileClipboard.canPaste) FileOperations.paste(path)
    }
    function trashSelection() {
        const paths = folder.selectedPaths()
        if (!paths.length) return
        if (isTrash) confirmDelete(paths)
        else FileOperations.trash(paths)
    }
    function deleteSelection() {
        const paths = folder.selectedPaths()
        if (paths.length) confirmDelete(paths)
    }
    function restoreSelection() {
        const paths = folder.selectedPaths()
        if (paths.length) FileOperations.restore(paths)
    }
    function newFolder() {
        if (isTrash || folder.searchMode) return
        const p = FileOperations.newFolder(path)
        if (p.length) { folder.selectPaths([p]); renamingPath = p }
    }
    function newTextFile() {
        if (isTrash || folder.searchMode) return
        const p = FileOperations.newTextFile(path)
        if (p.length) { folder.selectPaths([p]); renamingPath = p }
    }
    function startRename() {
        const paths = folder.selectedPaths()
        if (paths.length === 1 && !isTrash) renamingPath = paths[0]
    }
    function commitRename(oldPath, name) {
        // Leave the editor's signal handler before it goes away.
        Qt.callLater(() => {
            renamingPath = ""
            const renamed = FileOperations.rename(oldPath, name)
            if (renamed.length) folder.selectPaths([renamed])
            tab.forceActiveFocus()
        })
    }
    function cancelRename() {
        Qt.callLater(() => { renamingPath = ""; tab.forceActiveFocus() })
    }
    function copyPaths(paths) {
        FileClipboard.copyText(paths.join("\n"))
        Notifier.show(paths.length > 1 ? "Paths copied." : "Path copied.", "good")
    }
    function selectedOrFolder() {
        const paths = folder.selectedPaths()
        return paths.length ? paths : [path]
    }

    // ---- Mouse -------------------------------------------------------------

    property int pressIndex: -1
    property point pressPos: Qt.point(0, 0)
    property bool pressDeferred: false
    property bool dragStarted: false

    function itemPressed(index, event) {
        tab.forceActiveFocus()
        if (event.button === Qt.MiddleButton) {
            if (folder.isDirAt(index)) openInNewTab(folder.pathAt(index))
            return
        }
        currentIndex = index
        const ctrl = event.modifiers & Qt.ControlModifier
        const shift = event.modifiers & Qt.ShiftModifier
        if (event.button === Qt.RightButton) {
            if (!folder.isSelected(index)) folder.select(index, 0)
            itemMenu.show()
            return
        }
        pressIndex = index
        pressPos = Qt.point(event.x, event.y)
        dragStarted = false
        pressDeferred = false
        if (shift) folder.select(index, ctrl ? 3 : 2)
        else if (ctrl) folder.select(index, 1)
        else if (folder.isSelected(index)) pressDeferred = true // maybe a drag of the whole selection
        else folder.select(index, 0)
    }
    function itemMoved(index, event, area) {
        if (!(event.buttons & Qt.LeftButton) || dragStarted || pressIndex < 0) return
        if (Math.abs(event.x - pressPos.x) + Math.abs(event.y - pressPos.y) < 10) return
        if (!folder.isSelected(pressIndex) || isTrash) return
        dragStarted = true
        pressDeferred = false
        startDrag(area.parent)
    }
    function itemReleased(index, event) {
        if (pressDeferred && !dragStarted && event.button === Qt.LeftButton) folder.select(index, 0)
        pressDeferred = false
        pressIndex = -1
    }

    // ---- Drag and drop -----------------------------------------------------

    Item {
        id: dragSource
        width: 1
        height: 1
        property var paths: []
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction | Qt.LinkAction
        Drag.proposedAction: Qt.MoveAction
        Drag.mimeData: ({ "text/uri-list": Explorer.uriList(dragSource.paths) })
        Drag.onDragFinished: dropAction => { dragSource.Drag.active = false }
    }

    function startDrag(delegate) {
        dragSource.paths = folder.selectedPaths()
        if (!dragSource.paths.length) return
        // The dragged item's picture follows the pointer.
        if (delegate && delegate.width > 0) {
            delegate.grabToImage(result => {
                dragSource.Drag.imageSource = result.url
                dragSource.Drag.active = true
            }, Qt.size(Math.min(delegate.width, 240), Math.min(delegate.height, 140)))
        } else {
            dragSource.Drag.active = true
        }
    }
    function dragEntered(drag, target) {
        const sources = Explorer.localPaths(drag.urls)
        drag.accepted = sources.length > 0 && sources.indexOf(target) < 0
            && !sources.every(p => Explorer.parentPath(p) === target && drag.proposedAction !== Qt.CopyAction)
    }
    function dropInto(drop, target) {
        const sources = Explorer.localPaths(drop.urls)
        if (!sources.length || sources.indexOf(target) >= 0) return
        if (target === "trash:/") {
            FileOperations.trash(sources)
            drop.accept(Qt.MoveAction)
            return
        }
        const copy = drop.proposedAction === Qt.CopyAction
        if (!copy && sources.every(p => Explorer.parentPath(p) === target)) return
        FileOperations.drop(sources, target, copy)
        drop.accept(copy ? Qt.CopyAction : Qt.MoveAction)
    }

    // ---- Keyboard ----------------------------------------------------------

    property string typed: ""
    Timer { id: typedReset; interval: 900; onTriggered: tab.typed = "" }

    function typeAhead(text) {
        typed += text.toLowerCase()
        typedReset.restart()
        for (let i = 0; i < folder.count; i++) {
            if (folder.nameAt(i).toLowerCase().startsWith(typed)) {
                currentIndex = i
                folder.select(i, 0)
                view.positionViewAtIndex(i, GridView.Contain)
                return
            }
        }
    }

    function moveCursor(key, shift, ctrl) {
        const n = folder.count
        if (!n) return
        const cols = listMode ? 1 : Math.max(1, Math.floor(grid.width / grid.cellWidth))
        const page = listMode ? Math.max(1, Math.floor(list.height / 34) - 2)
                              : cols * Math.max(1, Math.floor(grid.height / grid.cellHeight))
        let i = currentIndex
        if (i < 0 || i >= n) {
            i = key === Qt.Key_End ? n - 1 : 0
        } else {
            switch (key) {
            case Qt.Key_Left: i -= listMode ? 0 : 1; break
            case Qt.Key_Right: i += listMode ? 0 : 1; break
            case Qt.Key_Up: i -= cols; break
            case Qt.Key_Down: i += cols; break
            case Qt.Key_Home: i = 0; break
            case Qt.Key_End: i = n - 1; break
            case Qt.Key_PageUp: i -= page; break
            case Qt.Key_PageDown: i += page; break
            }
        }
        i = Math.max(0, Math.min(n - 1, i))
        currentIndex = i
        folder.select(i, shift ? (ctrl ? 3 : 2) : 0)
        view.positionViewAtIndex(i, GridView.Contain)
    }

    Keys.onPressed: event => {
        if (renamingPath.length) return
        const ctrl = event.modifiers & Qt.ControlModifier
        const shift = event.modifiers & Qt.ShiftModifier
        const alt = event.modifiers & Qt.AltModifier
        switch (event.key) {
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (alt) showProperties(selectedOrFolder())
            else openSelection()
            break
        case Qt.Key_Backspace: goUp(); break
        case Qt.Key_Delete:
            if (shift || isTrash) deleteSelection()
            else trashSelection()
            break
        case Qt.Key_F2: startRename(); break
        case Qt.Key_Space:
            if (folder.selectedCount > 0) quickLook()
            break
        case Qt.Key_Escape:
            if (folder.selectedCount) folder.clearSelection()
            else if (query.length) query = ""
            else { event.accepted = false; return }
            break
        case Qt.Key_Menu: itemMenu.show(); break
        case Qt.Key_Left:
        case Qt.Key_Right:
        case Qt.Key_Up:
        case Qt.Key_Down:
        case Qt.Key_Home:
        case Qt.Key_End:
        case Qt.Key_PageUp:
        case Qt.Key_PageDown:
            if (alt) { event.accepted = false; return }
            moveCursor(event.key, shift, ctrl)
            break
        case Qt.Key_A:
            if (ctrl) folder.selectAll()
            else typeAhead(event.text)
            break
        case Qt.Key_C:
            if (ctrl) copySelection()
            else typeAhead(event.text)
            break
        case Qt.Key_X:
            if (ctrl) cutSelection()
            else typeAhead(event.text)
            break
        case Qt.Key_V:
            if (ctrl) paste()
            else typeAhead(event.text)
            break
        default:
            if (!ctrl && !alt && event.text.length === 1 && event.text > " ") typeAhead(event.text)
            else { event.accepted = false; return }
        }
        event.accepted = true
    }

    // ---- Views -------------------------------------------------------------

    readonly property Item view: listMode ? list : grid

    // Rubber band selection on the empty space of a view, and the menu of
    // the folder itself.
    component BandArea: MouseArea {
        id: area
        property Flickable flick
        property Item owner
        property point start: Qt.point(0, 0)
        property bool banding: false
        property bool additive: false
        z: -1
        y: flick.originY
        width: flick.width
        height: Math.max(flick.contentHeight, flick.height)
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        preventStealing: true
        onPressed: event => {
            owner.forceActiveFocus()
            additive = (event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0
            if (!additive) owner.model.clearSelection()
            if (event.button === Qt.RightButton) { owner.showMenu(); return }
            start = Qt.point(event.x, event.y)
            banding = false
        }
        onPositionChanged: event => {
            if (!(event.buttons & Qt.LeftButton)) return
            const x0 = Math.min(start.x, event.x), x1 = Math.max(start.x, event.x)
            const y0 = Math.min(start.y, event.y), y1 = Math.max(start.y, event.y)
            if (!banding && x1 - x0 + y1 - y0 < 6) return
            banding = true
            band.x = x0; band.y = y0; band.width = x1 - x0; band.height = y1 - y0
            owner.model.selectRows(owner.rowsInRect(x0, y0 + area.y, x1, y1 + area.y), additive)
        }
        onReleased: banding = false
        Rectangle {
            id: band
            visible: area.banding
            color: Theme.wash(Theme.accent, 0.14)
            border.width: 1
            border.color: Theme.accentLine
            radius: 2
        }
    }

    function showMenu() { itemMenu.show() }
    function showMenuAt(x, y) { itemMenu.showAt(x, y) }
    function closeMenus() { itemMenu.close() }
    function selectFirstFile() {
        for (let i = 0; i < folder.count; i++) {
            if (!folder.isDirAt(i)) {
                currentIndex = i
                folder.select(i, 0)
                return
            }
        }
    }

    function rowsInRect(x0, y0, x1, y1) {
        const rows = []
        const n = folder.count
        if (listMode) {
            const a = Math.max(0, Math.floor(y0 / 34)), b = Math.min(n - 1, Math.floor(y1 / 34))
            for (let i = a; i <= b; i++) rows.push(i)
            return rows
        }
        const cw = grid.cellWidth, ch = grid.cellHeight
        const cols = Math.max(1, Math.floor(grid.width / cw))
        const c0 = Math.max(0, Math.floor(x0 / cw)), c1 = Math.min(cols - 1, Math.floor(x1 / cw))
        const r0 = Math.max(0, Math.floor(y0 / ch)), r1 = Math.floor(y1 / ch)
        for (let r = r0; r <= r1; r++)
            for (let c = c0; c <= c1; c++) {
                const i = r * cols + c
                if (i < n) rows.push(i)
            }
        return rows
    }

    // Drops on the empty space go into this folder.
    DropArea {
        anchors.fill: parent
        enabled: !tab.isTrash && !folder.searchMode
        onEntered: drag => tab.dragEntered(drag, tab.path)
        onDropped: drop => tab.dropInto(drop, tab.path)
    }

    GridView {
        id: grid
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 6
        anchors.topMargin: 6
        visible: !tab.listMode
        focus: !tab.listMode
        model: tab.listMode ? null : folder
        cellWidth: Math.floor(width / Math.max(1, Math.floor(width / 118)))
        cellHeight: 136
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        currentIndex: -1
        reuseItems: true
        cacheBuffer: 400
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: GridItem { tab: grid.parent }
        BandArea { flick: grid; owner: tab }
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        visible: tab.listMode
        focus: tab.listMode
        model: tab.listMode ? folder : null
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        currentIndex: -1
        reuseItems: true
        cacheBuffer: 400
        headerPositioning: ListView.OverlayHeader
        header: ListHeader { width: list.width; tab: list.parent }
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: ListItem { tab: list.parent }
        BandArea { flick: list; owner: tab }
    }

    // Empty folder, no results, an error.
    EmptyState {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -20
        visible: folder.count === 0 && !folder.loading && !folder.searching
        tone: folder.error.length ? Theme.warning : Theme.textMuted
        iconName: folder.error.length ? "messagebox_warning-symbolic"
                : folder.searchMode || tab.query.length ? "edit-find-symbolic"
                : tab.isTrash ? "user-trash-symbolic" : "folder-symbolic"
        title: folder.error.length ? "Can't open this folder"
             : folder.searchMode ? "Nothing found"
             : tab.query.length ? "No matches here"
             : tab.isTrash ? "The trash is empty" : "This folder is empty"
        text: folder.error.length ? folder.error
            : folder.searchMode ? "Nothing below " + Places.displayName(tab.path) + " has “" + folder.searchText + "” in its name."
            : tab.query.length ? "Press Enter to search the folders inside too."
            : tab.isTrash ? "Deleted files wait here until you empty the trash."
            : "Drop files here, or paste with Ctrl+V."
    }

    Spinner {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 60
        visible: (folder.loading || folder.searching) && folder.count === 0
        size: 28
    }

    ItemMenu {
        id: itemMenu
        tab: tab
    }
}
