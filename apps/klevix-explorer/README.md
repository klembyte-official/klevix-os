# klevix-explorer

Klevix Explorer, the Klevix file manager (Qt 6 / QML + C++, built with the
other apps from `apps/CMakeLists.txt`, design system `org.klevix.ui`).

## What it does

- **Sidebar**: Home and your folders (XDG user directories), the mounted
  drives with how full they are (removable media under `/media` and
  `/run/media` get an eject button: `udisksctl unmount` then `power-off`),
  and the trash. Drag its edge to resize it; middle-click opens a place in a
  new tab; files dropped on a place go there.
- **Toolbar**: back, forward, up, reload; the address bar (click a crumb, or
  click beside them / press Ctrl+L to type a path, `~` works); search (filters
  the folder as you type, Enter searches every folder below in a worker
  thread, results show their folder); New folder / text file; cut, copy,
  paste, rename, trash; sort; icons or details view (sortable columns, the
  Name column can be resized); show hidden files.
- **Tabs**: Ctrl+T, Ctrl+W, Ctrl+Tab, middle-click a folder or a tab.
- **Open**: folders open in place, files with their default app; the menu
  has *Open with…* (the apps whose `.desktop` file lists that kind of file,
  the default first), *Open terminal here* (WezTerm, else Konsole), *Copy
  path* and *Properties* (folder sizes are counted in the background).
- **File operations** (copy, move, paste, drag and drop, trash, delete,
  restore, empty trash) run one after the other in a worker thread with a
  progress card and Cancel. A taken name asks: keep both (`name (2).ext`),
  replace (folders merge) or skip, optionally for every conflict of the job.
  Symbolic links are copied, moved and deleted as links, never followed;
  nothing goes through a shell.
- **Clipboard** in the formats Dolphin and the desktop use (`text/uri-list`,
  `x-special/gnome-copied-files`, `application/x-kde-cutselection`), so copy
  and paste work between them. Cut items are shown faded.
- **Trash**: the freedesktop.org Trash specification, implemented here:
  `$XDG_DATA_HOME/Trash` for the home drive, `$topdir/.Trash/$uid` or
  `$topdir/.Trash-$uid` on other drives, shared with Dolphin and Plasma. The
  trash view shows where each item came from; Restore, Delete permanently and
  Empty trash.
- **Quick Look**: Space on a picture or text file; left/right step through
  the folder, Enter opens, Space or Escape closes.
- **Keyboard**: arrows, Home/End, Page Up/Down (Shift extends), Enter,
  Backspace (up), Alt+Left/Right/Up, Ctrl+A/C/X/V, F2, Delete, Shift+Delete
  (asks first), Alt+Enter, Ctrl+L, Ctrl+F, Ctrl+H, Ctrl+N (new window),
  Ctrl+Shift+N (new folder), F5; typing a name jumps to it. Ctrl/Shift+click
  and rubber-band selection with the mouse.
- **Remembered** per user in `~/.config/klevix/org.klevix.explorer.conf`:
  view, sort, hidden files, sidebar and Name column width.

`klevix-explorer [paths or URLs…]` opens a window with one tab per folder (a
file opens its folder with the file selected; `trash:/` opens the trash).
Every start opens a new window in the one running process (cheaper on RAM).
`--page documents|downloads|pictures|…|trash` opens that place.

## Memory and idle

Only the folder on screen is watched (one inotify watch per window); the
drive list follows the kernel's mount-table notification and the clipboard
its change signal. Thumbnails are decoded in the background at the size
shown (pictures under 20 MB) and kept in Qt's image cache. Nothing polls.

## Code

| File | What it does |
| --- | --- |
| `src/foldermodel.*` | `FolderModel`: a folder, the trash or search results as a list model (read and searched in worker threads, watched only while on screen, updated in place, selection) |
| `src/fileoperations.*` | `FileOperations`: copy, move, trash, delete, restore, empty trash in a worker thread; conflicts; new folder/file, rename |
| `src/trash.*` | the freedesktop.org Trash specification |
| `src/fileclipboard.*` | `FileClipboard`: files on the system clipboard |
| `src/places.*` | `Places`: user folders, drives, eject, breadcrumbs, free space |
| `src/explorer.*` | `Explorer`: open / open with / terminal, properties, folder size, Quick Look, path helpers |
| `src/fsutil.*` | link-safe helpers (exists, same drive, unique names, tree size, delete a tree) |
| `qml/Main.qml` | the window: sidebar, tabs, toolbars, dialogs, shortcuts |
| `qml/FolderTab.qml` | one tab: history, views, mouse, keyboard, drag and drop |

Screenshots: `tools/app-shots.sh klevix-explorer out/explorer` (pages
`home`, `documents`, `pictures`, `quicklook`, `menu`, `properties`,
`list-view`, `search`, `trash`; seed a few files in that home for content).
