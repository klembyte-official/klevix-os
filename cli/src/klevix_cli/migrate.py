# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""klevix migrate: bring files, bookmarks and the wallpaper over from Windows.

`scan` lists the Windows drives (NTFS, BitLocker) and, per Windows user, the
known folders with their sizes, the browser bookmarks and the wallpaper.
As the user it looks only at drives that are already mounted; as root
(pkexec) it mounts the others read-only for a moment. `--source-dir` looks
at a plain folder instead (a backup, a USB drive).

`copy` copies the chosen items into the user's own folders. A Windows drive
is only ever mounted read-only and never written. Nothing in the home folder
is overwritten: a different file with the same name gets "name (2).ext",
and a file that is already there (same size and time) is skipped, so a
second run resumes where the first one stopped. The copying itself always
runs as the user: run as root, the command only mounts the drive and hands
the rest to a copy of itself running as the user who asked (PKEXEC_UID).

Nothing is sent anywhere.
"""

from __future__ import annotations

import contextlib
import html
import json
import os
import shutil
import signal
import sqlite3
import stat
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass, field
from pathlib import Path

from .common import EXIT_FAILED, EXIT_OK, Failure, Output

MOUNT_BASE = Path("/run/klevix-migrate")

# (item, label, XDG key, default folder name in the home)
FOLDERS = [
    ("desktop", "Desktop", "XDG_DESKTOP_DIR", "Desktop"),
    ("documents", "Documents", "XDG_DOCUMENTS_DIR", "Documents"),
    ("downloads", "Downloads", "XDG_DOWNLOAD_DIR", "Downloads"),
    ("pictures", "Pictures", "XDG_PICTURES_DIR", "Pictures"),
    ("music", "Music", "XDG_MUSIC_DIR", "Music"),
    ("videos", "Videos", "XDG_VIDEOS_DIR", "Videos"),
]
FOLDER_ITEMS = [f[0] for f in FOLDERS]
ITEMS = [*FOLDER_ITEMS, "bookmarks", "wallpaper"]
# Folders OneDrive can take over ("Back up important folders").
ONEDRIVE_ITEMS = {"desktop", "documents", "pictures"}

SKIP_USERS = {"default", "default user", "public", "all users", "desktop.ini", "wdagutilityaccount"}
# Windows housekeeping files that mean nothing on Klevix.
SKIP_FILES = {"desktop.ini", "thumbs.db", "ehthumbs.db", "ehthumbs_vista.db", ".ds_store"}
SKIP_SUFFIXES = (".lnk",)

# Chromium-based browsers: name and the folder under AppData/Local.
CHROMIUM = [
    ("Chrome", ("Google", "Chrome")),
    ("Edge", ("Microsoft", "Edge")),
    ("Brave", ("BraveSoftware", "Brave-Browser")),
    ("Vivaldi", ("Vivaldi",)),
    ("Chromium", ("Chromium",)),
]
WALLPAPER = ("AppData", "Roaming", "Microsoft", "Windows", "Themes", "TranscodedWallpaper")
BOOKMARKS_FOLDER = "Imported bookmarks"

PROGRESS_INTERVAL = 0.25  # at most four progress events a second
SAME_TIME_NS = 2_000_000_000  # FAT drives keep times to 2 seconds
CHUNK = 1 << 20

HIBERNATED = (
    "Windows didn't shut down completely on this drive (Fast Startup or hibernation), so it can't be "
    "opened safely. Start Windows, choose Shut down while holding Shift (or turn off Fast Startup), "
    "then try again."
)
LOCKED = "This drive is locked with BitLocker. Unlock it in Windows (or with your recovery key) first."

O_NOFOLLOW = getattr(os, "O_NOFOLLOW", 0)
O_BINARY = getattr(os, "O_BINARY", 0)


def _is_root() -> bool:
    return hasattr(os, "geteuid") and os.geteuid() == 0


# ---- Looking at a Windows tree ---------------------------------------------------


def child(parent: Path | None, name: str, want_dir: bool = True) -> Path | None:
    """`parent/name`, matched without regard to case, never through a link."""
    if parent is None:
        return None
    candidates = [parent / name]
    try:
        with os.scandir(parent) as it:
            candidates += [Path(e.path) for e in it if e.name.lower() == name.lower() and e.name != name]
    except OSError:
        return None
    for path in candidates:
        try:
            st = os.lstat(path)
        except OSError:
            continue
        if stat.S_ISLNK(st.st_mode):
            continue
        if stat.S_ISDIR(st.st_mode) if want_dir else stat.S_ISREG(st.st_mode):
            return path
    return None


def descend(parent: Path | None, *names: str, want_dir: bool = True) -> Path | None:
    for i, name in enumerate(names):
        parent = child(parent, name, want_dir=want_dir if i == len(names) - 1 else True)
    return parent


def skip_file(name: str) -> bool:
    low = name.lower()
    return low in SKIP_FILES or low.endswith(SKIP_SUFFIXES) or low.startswith("~$")


def online_only(st: os.stat_result) -> bool:
    """A OneDrive "online-only" placeholder: a size, but no data on this disk."""
    blocks = getattr(st, "st_blocks", None)
    return blocks == 0 and st.st_size > 4096


@dataclass
class FileEntry:
    path: str
    rel: str  # relative to the folder it came from, with "/"
    size: int
    mtime_ns: int


@dataclass
class Walk:
    files: list[FileEntry] = field(default_factory=list)
    errors: list[str] = field(default_factory=list)
    online: int = 0  # OneDrive placeholders, left out
    size: int = 0
    count: int = 0


def walk(root: Path, keep: bool = True, check=None) -> Walk:
    """The regular files under root. Links and reparse points are never
    followed. With keep=False only the totals are kept (for the scan)."""
    result = Walk()
    stack: list[tuple[str, str]] = [(str(root), "")]
    while stack:
        if check is not None:
            check()
        directory, rel = stack.pop()
        try:
            it = os.scandir(directory)
        except OSError:
            result.errors.append(rel or ".")
            continue
        with it:
            for entry in it:
                name = entry.name
                sub = f"{rel}/{name}" if rel else name
                try:
                    if entry.is_symlink():
                        continue
                    if entry.is_dir(follow_symlinks=False):
                        if name.lower() not in ("$recycle.bin", "system volume information"):
                            stack.append((entry.path, sub))
                        continue
                    if not entry.is_file(follow_symlinks=False) or skip_file(name):
                        continue
                    st = entry.stat(follow_symlinks=False)
                except OSError:
                    result.errors.append(sub)
                    continue
                if online_only(st):
                    result.online += 1
                    continue
                result.size += st.st_size
                result.count += 1
                if keep:
                    result.files.append(FileEntry(entry.path, sub, st.st_size, st.st_mtime_ns))
    return result


def measure(dirs: list[Path]) -> tuple[int, int, int]:
    """(bytes, files, online-only files) under the given folders."""
    size = files = online = 0
    for d in dirs:
        w = walk(d, keep=False)
        size, files, online = size + w.size, files + w.count, online + w.online
    return size, files, online


def folder_sources(profile: Path, item: str) -> list[Path]:
    """The folders on the Windows side for one item: the user's own, plus the
    OneDrive one when OneDrive took it over."""
    label = dict((f[0], f[1]) for f in FOLDERS)[item]
    found = []
    own = child(profile, label)
    if own is not None:
        found.append(own)
    if item in ONEDRIVE_ITEMS:
        try:
            with os.scandir(profile) as it:
                clouds = sorted(e.path for e in it if e.name.lower().startswith("onedrive")
                                and e.is_dir(follow_symlinks=False))  # fmt: skip
        except OSError:
            clouds = []
        for cloud in clouds:
            redirected = child(Path(cloud), label)
            if redirected is not None:
                found.append(redirected)
    return found


def chromium_profiles(profile: Path) -> list[tuple[str, str, Path]]:
    """(browser, profile name, Bookmarks file) for Chrome, Edge, Brave..."""
    found = []
    local = descend(profile, "AppData", "Local")
    for browser, parts in CHROMIUM:
        data = descend(local, *parts, "User Data")
        if data is None:
            continue
        try:
            with os.scandir(data) as it:
                names = sorted(e.name for e in it if e.is_dir(follow_symlinks=False))
        except OSError:
            continue
        for name in names:
            if name != "Default" and not name.startswith("Profile "):
                continue
            path = child(data / name, "Bookmarks", want_dir=False)
            if path is not None:
                found.append((browser, name, path))
    return found


def firefox_profiles(profile: Path) -> list[tuple[str, str, Path]]:
    found = []
    profiles = descend(profile, "AppData", "Roaming", "Mozilla", "Firefox", "Profiles")
    if profiles is None:
        return found
    try:
        with os.scandir(profiles) as it:
            names = sorted(e.name for e in it if e.is_dir(follow_symlinks=False))
    except OSError:
        return found
    for name in names:
        path = child(profiles / name, "places.sqlite", want_dir=False)
        if path is not None:
            # "abcd1234.default-release" -> "default-release"
            found.append(("Firefox", name.split(".", 1)[-1] or name, path))
    return found


def browser_profiles(profile: Path) -> list[tuple[str, str, Path]]:
    return chromium_profiles(profile) + firefox_profiles(profile)


def wallpaper_file(profile: Path) -> Path | None:
    return descend(profile, *WALLPAPER, want_dir=False)


def windows_users(volume: Path) -> list[Path]:
    """The user folders on a Windows drive (none without Windows/ and Users/)."""
    users = child(volume, "Users")
    if users is None or child(volume, "Windows") is None:
        return []
    found = []
    try:
        with os.scandir(users) as it:
            entries = sorted(it, key=lambda e: e.name.lower())
    except OSError:
        return []
    for entry in entries:
        low = entry.name.lower()
        if low in SKIP_USERS or low.startswith("defaultuser") or entry.is_symlink():
            continue
        if entry.is_dir(follow_symlinks=False):
            found.append(Path(entry.path))
    return found


def resolve_profile(source: Path, user: str | None) -> Path:
    """The user folder to copy from: `source/Users/<user>` for a Windows
    drive or folder that has one, else the folder itself (a backup)."""
    if user:
        if user in (".", "..") or "/" in user or "\\" in user:
            raise Failure(f"'{user}' is not a Windows user name")
        found = child(child(source, "Users"), user)
        if found is not None:
            return found
        if child(source, "Users") is not None and child(source, "Windows") is not None:
            raise Failure(f"there is no Windows user called '{user}' there")
    return source


# ---- Bookmarks ----------------------------------------------------------------------

# A bookmark tree node: {"title", "url"} for a link, {"title", "children"} for
# a folder; "added" is seconds since 1970; "toolbar" marks the toolbar folder.

WEBKIT_EPOCH = 11644473600  # seconds from 1601-01-01 to 1970-01-01


def _webkit_seconds(value) -> int:
    try:
        number = int(value)
    except (TypeError, ValueError):
        return 0
    return max(0, number // 1_000_000 - WEBKIT_EPOCH) if number else 0


def read_chromium(path: Path) -> list[dict]:
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    roots = data.get("roots", {})

    def convert(node: dict) -> dict | None:
        added = _webkit_seconds(node.get("date_added"))
        if node.get("type") == "url":
            url = node.get("url", "")
            return {"title": node.get("name", ""), "url": url, "added": added} if url else None
        children = [c for c in (convert(n) for n in node.get("children", [])) if c]
        return {"title": node.get("name", ""), "children": children, "added": added}

    tree = []
    for key, title, toolbar in (
        ("bookmark_bar", "Bookmarks bar", True),
        ("other", "Other bookmarks", False),
        ("synced", "Mobile bookmarks", False),
    ):
        if key in roots:
            folder = convert(roots[key])
            if folder and folder["children"]:
                folder["title"] = title
                folder["toolbar"] = toolbar
                tree.append(folder)
    return tree


def read_firefox(path: Path) -> list[dict]:
    """Read places.sqlite from a temporary copy (the original stays untouched)."""
    with tempfile.TemporaryDirectory(prefix="klevix-places-") as tmp:
        copy = Path(tmp, "places.sqlite")
        shutil.copyfile(path, copy)
        wal = path.with_name(path.name + "-wal")
        has_wal = wal.is_file() and not wal.is_symlink()
        if has_wal:
            shutil.copyfile(wal, Path(tmp, "places.sqlite-wal"))
        # With a write-ahead log, SQLite has to fold it into the copy first.
        uri = copy.as_uri() + ("" if has_wal else "?mode=ro")
        con = sqlite3.connect(uri, uri=True)
        try:
            rows = con.execute(
                "SELECT b.id, b.type, b.parent, b.title, b.dateAdded, b.guid, p.url "
                "FROM moz_bookmarks b LEFT JOIN moz_places p ON b.fk = p.id "
                "ORDER BY b.parent, b.position"
            ).fetchall()
        finally:
            con.close()
    children: dict[int, list[tuple]] = {}
    by_guid = {}
    for row in rows:
        children.setdefault(row[2], []).append(row)
        by_guid[row[5]] = row

    def convert(row: tuple, depth: int = 0) -> dict | None:
        rid, kind, _parent, title, added, _guid, url = row
        seconds = int(added or 0) // 1_000_000
        if kind == 1:
            if not url or url.startswith("place:"):
                return None
            return {"title": title or "", "url": url, "added": seconds}
        if kind == 2 and depth < 64:
            kids = [c for c in (convert(r, depth + 1) for r in children.get(rid, [])) if c]
            return {"title": title or "", "children": kids, "added": seconds}
        return None

    tree = []
    for guid, title, toolbar in (
        ("toolbar_____", "Bookmarks toolbar", True),
        ("menu________", "Bookmarks menu", False),
        ("unfiled_____", "Other bookmarks", False),
        ("mobile______", "Mobile bookmarks", False),
    ):
        if guid in by_guid:
            folder = convert(by_guid[guid])
            if folder and folder["children"]:
                folder["title"] = title
                folder["toolbar"] = toolbar
                tree.append(folder)
    return tree


def read_bookmarks(browser: str, path: Path) -> list[dict]:
    return read_firefox(path) if browser == "Firefox" else read_chromium(path)


def count_links(tree: list[dict]) -> int:
    return sum(count_links(n["children"]) if "children" in n else 1 for n in tree)


def bookmarks_html(tree: list[dict]) -> str:
    """The Netscape bookmark file every browser can import."""
    esc = html.escape
    lines = [
        "<!DOCTYPE NETSCAPE-Bookmark-file-1>",
        "<!-- This is an automatically generated file.",
        "     It will be read and overwritten.",
        "     DO NOT EDIT! -->",
        '<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">',
        "<TITLE>Bookmarks</TITLE>",
        "<H1>Bookmarks</H1>",
        "<DL><p>",
    ]

    def emit(nodes: list[dict], depth: int) -> None:
        pad = "    " * depth
        for node in nodes:
            added = f' ADD_DATE="{node.get("added", 0)}"' if node.get("added") else ""
            if "children" in node:
                toolbar = ' PERSONAL_TOOLBAR_FOLDER="true"' if node.get("toolbar") else ""
                lines.append(f"{pad}<DT><H3{added}{toolbar}>{esc(node['title'])}</H3>")
                lines.append(f"{pad}<DL><p>")
                emit(node["children"], depth + 1)
                lines.append(f"{pad}</DL><p>")
            else:
                title = node.get("title") or node["url"]
                lines.append(f'{pad}<DT><A HREF="{esc(node["url"])}"{added}>{esc(title)}</A>')

    emit(tree, 1)
    lines.append("</DL><p>")
    return "\n".join(lines) + "\n"


# ---- Drives ------------------------------------------------------------------------


def parse_lsblk(text: str, probe=None) -> list[dict]:
    """NTFS and BitLocker partitions from `lsblk -J -b -o PATH,FSTYPE,LABEL,SIZE,MOUNTPOINTS,TYPE`."""
    try:
        devices = json.loads(text).get("blockdevices", [])
    except (ValueError, AttributeError):
        return []
    found = []

    def visit(nodes: list[dict]) -> None:
        for node in nodes:
            fstype = (node.get("fstype") or "").lower()
            label = node.get("label") or ""
            if not fstype and probe is not None and not node.get("children") and node.get("path"):
                # No udev data (a container, or udev still busy): ask blkid.
                fstype, label = probe(node["path"])
            if fstype in ("ntfs", "bitlocker"):
                mounts = [m for m in (node.get("mountpoints") or []) if m]
                found.append({
                    "device": node.get("path", ""),
                    "fstype": fstype,
                    "label": label,
                    "size": int(node.get("size") or 0),
                    "mountpoint": mounts[0] if mounts else "",
                })  # fmt: skip
            visit(node.get("children") or [])

    visit(devices)
    return found


def partitions() -> list[dict]:
    try:
        proc = subprocess.run(
            ["lsblk", "-J", "-b", "-o", "PATH,FSTYPE,LABEL,SIZE,MOUNTPOINTS,TYPE"],
            capture_output=True, text=True, timeout=30,
        )  # fmt: skip
    except (OSError, subprocess.SubprocessError):
        return []
    return parse_lsblk(proc.stdout, probe=_blkid if _is_root() else None)


def _blkid(device: str) -> tuple[str, str]:
    try:
        proc = subprocess.run(
            ["blkid", "-p", "-o", "export", device], capture_output=True, text=True, timeout=30
        )
    except (OSError, subprocess.SubprocessError):
        return "", ""
    values = dict(line.split("=", 1) for line in proc.stdout.splitlines() if "=" in line)
    return values.get("TYPE", "").lower(), values.get("LABEL", "")


def mount_readonly(device: str, uid: int | None = None, gid: int | None = None) -> Path:
    """Mount a Windows partition read-only under /run/klevix-migrate."""
    MOUNT_BASE.mkdir(mode=0o755, parents=True, exist_ok=True)
    os.chmod(MOUNT_BASE, 0o755)
    point = MOUNT_BASE / Path(device).name
    if os.path.ismount(point):
        raise Failure(f"{device} is already being read by another copy")
    point.mkdir(mode=0o700, exist_ok=True)
    owner = f"uid={uid},gid={gid}," if uid is not None else ""
    options = f"ro,nosuid,nodev,noexec,{owner}umask=077"
    errors = []
    for fstype in ("ntfs3", "ntfs-3g"):
        try:
            proc = subprocess.run(
                ["mount", "-t", fstype, "-o", options, device, str(point)], capture_output=True, text=True
            )
        except OSError as exc:
            errors.append(str(exc))
            continue
        if proc.returncode == 0:
            return point
        errors.append(proc.stderr)
    with contextlib.suppress(OSError):
        point.rmdir()
    why = " ".join(errors).lower()
    if "hibernat" in why or "fast startup" in why or "unclean" in why or "dirty" in why:
        raise Failure(HIBERNATED)
    raise Failure(f"{device} could not be opened ({' '.join(errors).strip() or 'unknown error'})")


def unmount(point: Path) -> None:
    if subprocess.run(["umount", str(point)], capture_output=True).returncode != 0:
        subprocess.run(["umount", "-l", str(point)], capture_output=True)
    with contextlib.suppress(OSError):
        point.rmdir()


def _terminate_cleanly() -> None:
    """Turn SIGTERM/SIGHUP into an exception, so cleanup (unmounting) runs."""

    def stop(signum, frame):
        raise KeyboardInterrupt

    for sig in (getattr(signal, "SIGTERM", None), getattr(signal, "SIGHUP", None)):
        if sig is not None:
            signal.signal(sig, stop)


# ---- Scan ---------------------------------------------------------------------------


def scan_profile(out: Output, source: str, name: str, profile: Path) -> None:
    """Events for one Windows user (or one backup folder)."""
    out.event("user", name, source=source, name=name, path=str(profile))
    for item, label, _key, _default in FOLDERS:
        dirs = folder_sources(profile, item)
        size, files, online = measure(dirs) if dirs else (0, 0, 0)
        out.event(
            "folder",
            f"  {label}: {files} files, {_human(size)}" if dirs else "",
            source=source, user=name, item=item, label=label,
            bytes=size, files=files, online_only=online, paths=[str(d) for d in dirs],
        )  # fmt: skip
    for browser, profile_name, path in browser_profiles(profile):
        try:
            count = count_links(read_bookmarks(browser, path))
        except (OSError, ValueError, sqlite3.Error):
            continue
        if count:
            out.event(
                "bookmarks", f"  {browser} bookmarks ({profile_name}): {count}",
                source=source, user=name, browser=browser, profile=profile_name, count=count,
            )  # fmt: skip
    wallpaper = wallpaper_file(profile)
    if wallpaper is not None:
        out.event("wallpaper", "  Desktop wallpaper", source=source, user=name,
                  bytes=wallpaper.stat().st_size)  # fmt: skip


def scan_folder(out: Output, folder: Path) -> int:
    if not folder.is_dir():
        raise Failure(f"{folder} is not a folder")
    source = str(folder)
    users = windows_users(folder)
    out.event("drive", f"{folder}", source=source, device="", label=folder.name, size=0,
              state="ready" if users else "folder", mountpoint=source, message="")  # fmt: skip
    if users:
        for profile in users:
            scan_profile(out, source, profile.name, profile)
        return len(users)
    scan_profile(out, source, folder.name or source, folder)
    return 1


def scan_drives(out: Output, details: bool) -> tuple[int, int]:
    root = _is_root()
    drives = users = 0
    for part in partitions():
        drives += 1
        base = {"source": part["device"], "device": part["device"], "label": part["label"],
                "size": part["size"], "mountpoint": part["mountpoint"]}  # fmt: skip
        name = part["label"] or Path(part["device"]).name
        if part["fstype"] == "bitlocker":
            out.event("drive", f"{name}: locked (BitLocker)", **base, state="locked", message=LOCKED)
            continue
        if not details:
            out.event("drive", f"{name}: Windows drive (NTFS)", **base, state="found", message="")
            continue
        mounted = None
        volume = Path(part["mountpoint"]) if part["mountpoint"] else None
        try:
            if volume is None:
                if not root:
                    out.event("drive", f"{name}: needs administrator rights to look inside", **base,
                              state="needs-admin", message="Look on this computer to open this drive.")  # fmt: skip
                    continue
                try:
                    mounted = volume = mount_readonly(part["device"])
                except Failure as exc:
                    out.event("drive", f"{name}: {exc}", **base, state="cannot-open", message=str(exc))
                    continue
            found = windows_users(volume)
            if not found:
                out.event("drive", f"{name}: no Windows user folders", **base, state="no-windows",
                          message="There are no Windows user folders on this drive.")  # fmt: skip
                continue
            out.event("drive", f"{name}: Windows", **base, state="ready", message="")
            for profile in found:
                users += 1
                scan_profile(out, part["device"], profile.name, profile)
        finally:
            if mounted is not None:
                unmount(mounted)
    return drives, users


def cmd_scan(args, out: Output) -> int:
    _terminate_cleanly()
    if args.source_dir:
        if _is_root():
            raise Failure("look at a folder as your own user, without administrator rights")
        users = scan_folder(out, Path(args.source_dir))
        out.event("done", "", drives=1, users=users)
        return EXIT_OK
    drives, users = scan_drives(out, details=not args.drives_only)
    if not drives:
        text = "No Windows drives found on this computer."
    elif args.drives_only:
        text = f"{drives} Windows drive(s) found."
    else:
        text = f"{drives} Windows drive(s), {users} Windows user(s) found."
    out.event("done", text, drives=drives, users=users)
    return EXIT_OK


# ---- Copy ---------------------------------------------------------------------------


class Cancelled(Exception):
    pass


class Stopper:
    """Asked to stop by SIGTERM, or (from Klevix Settings, whose copy may run
    as root through pkexec and so can't be signalled) by the word "cancel" in
    ~/.local/share/klevix/migrate-cancel."""

    def __init__(self, home: Path, watch: bool):
        data = os.environ.get("XDG_DATA_HOME") or str(home / ".local/share")
        self.file = Path(data, "klevix", "migrate-cancel") if watch else None
        self.stopped = False
        self.looked = 0.0

    def install(self) -> None:
        def stop(signum, frame):
            self.stopped = True

        for sig in (getattr(signal, "SIGTERM", None), getattr(signal, "SIGINT", None)):
            if sig is not None:
                signal.signal(sig, stop)

    def check(self) -> None:
        now = time.monotonic()
        if not self.stopped and self.file is not None and now - self.looked >= PROGRESS_INTERVAL:
            self.looked = now
            try:
                if os.path.isfile(self.file) and Path(self.file).read_text()[:16].strip() == "cancel":
                    self.stopped = True
            except OSError:
                pass
        if self.stopped:
            raise Cancelled


class Progress:
    def __init__(self, out: Output, stopper: Stopper, bytes_total: int, files_total: int):
        self.out, self.stopper = out, stopper
        self.bytes_total, self.files_total = bytes_total, files_total
        self.bytes_done = self.files_done = 0
        self.current = ""
        self.last = 0.0
        self.last_percent = -1

    def tick(self, force: bool = False) -> None:
        now = time.monotonic()
        if not force and now - self.last < PROGRESS_INTERVAL:
            return
        self.last = now
        self.stopper.check()
        percent = int(100 * self.bytes_done / self.bytes_total) if self.bytes_total else 100
        text = ""
        if not self.out.json and (percent // 10 != self.last_percent // 10 or force):
            text = f"  {percent}%  ({self.files_done} of {self.files_total} files)"
        self.last_percent = percent
        self.out.event(
            "progress", text, bytes_done=self.bytes_done, bytes_total=self.bytes_total,
            files_done=self.files_done, files_total=self.files_total, current=self.current,
        )  # fmt: skip


def read_user_dirs(home: Path) -> dict[str, Path]:
    """The XDG user folders (~/.config/user-dirs.dirs), with the defaults."""
    dirs = {key: home / default for _item, _label, key, default in FOLDERS}
    try:
        text = (home / ".config/user-dirs.dirs").read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return dirs
    for line in text.splitlines():
        key, sep, value = line.strip().partition("=")
        if not sep or key not in dirs:
            continue
        value = value.strip().strip('"')
        if value.startswith("$HOME/"):
            path = home / value[len("$HOME/") :]
        elif value.startswith("/"):
            path = Path(value)
        else:
            continue
        if path != home:
            dirs[key] = path
    return dirs


def candidates(name: str):
    """name, then "name (2).ext", "name (3).ext"..."""
    yield name
    stem, dot, suffix = name.rpartition(".")
    if not stem or not dot:
        stem, suffix = name, ""
    else:
        suffix = "." + suffix
    for n in range(2, 10000):
        yield f"{stem} ({n}){suffix}"


def ensure_dir(parent: Path, name: str) -> Path:
    """A folder `name` in parent: the existing one, or a new one; a file or
    link already there under that name gets "name (2)" instead."""
    for candidate in _dir_candidates(name):
        path = parent / candidate
        try:
            os.mkdir(path, 0o755)
            return path
        except FileExistsError:
            st = os.lstat(path)
            if stat.S_ISDIR(st.st_mode):
                return path
    raise Failure(f"could not create a folder for {name} in {parent}")


def _dir_candidates(name: str):
    yield name
    for n in range(2, 10000):
        yield f"{name} ({n})"


def _same(st: os.stat_result, size: int, mtime_ns: int) -> bool:
    return stat.S_ISREG(st.st_mode) and st.st_size == size and abs(st.st_mtime_ns - mtime_ns) <= SAME_TIME_NS


def _publish(tmp: Path, target: Path) -> bool:
    """Give the finished temporary file its name, never replacing anything."""
    try:
        os.link(tmp, target)
    except FileExistsError:
        return False
    except OSError:
        # A filesystem without hard links: rename, after one more look.
        if os.path.lexists(target):
            return False
        os.rename(tmp, target)
        return True
    os.unlink(tmp)
    return True


def place_file(source: str, folder: Path, name: str, size: int, mtime_ns: int,
               progress: Progress | None = None) -> tuple[str, Path]:  # fmt: skip
    """Copy one file into folder: ("copied", path) or ("skipped", path) when the
    same file (size and time) is already there under its name or a "(n)" one."""
    for candidate in candidates(name):
        target = folder / candidate
        try:
            st = os.lstat(target)
        except FileNotFoundError:
            pass
        else:
            if _same(st, size, mtime_ns):
                return "skipped", target
            continue
        tmp = folder / f".{candidate}.klevix-part"
        try:
            with contextlib.suppress(FileNotFoundError):
                if stat.S_ISLNK(os.lstat(tmp).st_mode):
                    os.unlink(tmp)
            src_fd = os.open(source, os.O_RDONLY | O_NOFOLLOW | O_BINARY)
            with os.fdopen(src_fd, "rb") as src:
                fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | O_NOFOLLOW | O_BINARY, 0o644)
                with os.fdopen(fd, "wb") as dst:
                    while True:
                        chunk = src.read(CHUNK)
                        if not chunk:
                            break
                        dst.write(chunk)
                        if progress is not None:
                            progress.bytes_done += len(chunk)
                            progress.tick()
            os.utime(tmp, ns=(mtime_ns, mtime_ns))
            if _publish(tmp, target):
                return "copied", target
        except BaseException:
            with contextlib.suppress(OSError):
                os.unlink(tmp)
            raise
        with contextlib.suppress(OSError):
            os.unlink(tmp)
    raise Failure(f"no free name for {name} in {folder}")


def place_text(folder: Path, name: str, text: str) -> tuple[str, Path]:
    """Write a generated file; the same content already there is kept."""
    data = text.encode("utf-8")
    for candidate in candidates(name):
        target = folder / candidate
        try:
            st = os.lstat(target)
        except FileNotFoundError:
            tmp = folder / f".{candidate}.klevix-part"
            fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | O_NOFOLLOW | O_BINARY, 0o644)
            with os.fdopen(fd, "wb") as f:
                f.write(data)
            if _publish(tmp, target):
                return "copied", target
            os.unlink(tmp)
            continue
        if stat.S_ISREG(st.st_mode) and st.st_size == len(data):
            fd = os.open(target, os.O_RDONLY | O_NOFOLLOW | O_BINARY)
            with os.fdopen(fd, "rb") as f:
                if f.read() == data:
                    return "skipped", target
    raise Failure(f"no free name for {name} in {folder}")


def _safe_name(text: str) -> str:
    cleaned = "".join("-" if c in '/\\:*?"<>|' or ord(c) < 32 else c for c in text).strip(" .")
    return cleaned or "Bookmarks"


def _human(size: float) -> str:
    for unit in ("bytes", "KB", "MB", "GB"):
        if size < 1000:
            return f"{size:.0f} {unit}" if unit == "bytes" else f"{size:.1f} {unit}"
        size /= 1000
    return f"{size:.1f} TB"


def _parse_items(text: str) -> list[str]:
    items = [i.strip().lower() for i in text.split(",") if i.strip()]
    if "all" in items:
        return list(ITEMS)
    unknown = [i for i in items if i not in ITEMS]
    if unknown or not items:
        raise Failure(
            f"unknown item(s) {', '.join(unknown) or '(none)'}; choose from {', '.join(ITEMS)}, all"
        )
    return [i for i in ITEMS if i in items]


def set_wallpaper(path: Path) -> bool:
    tool = shutil.which("plasma-apply-wallpaperimage")
    if not tool:
        return False
    try:
        return subprocess.run([tool, str(path)], capture_output=True, timeout=30).returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def copy_as_user(out: Output, source: Path, user: str | None, items: list[str], home: Path,
                 stopper: Stopper) -> int:  # fmt: skip
    if not source.is_dir():
        raise Failure(f"{source} is not a folder")
    profile = resolve_profile(source, user)
    xdg = read_user_dirs(home)
    dest_of = {item: xdg[key] for item, _label, key, _d in FOLDERS}
    label_of = {item: label for item, label, _k, _d in FOLDERS}

    out.step("Looking at what to copy")
    plan: list[tuple[str, FileEntry]] = []
    problems: list[str] = []
    online = 0
    for item in items:
        if item not in FOLDER_ITEMS:
            continue
        for directory in folder_sources(profile, item):
            stopper.check()
            w = walk(directory, check=stopper.check)
            plan += [(item, f) for f in w.files]
            problems += [f"{label_of[item]}/{e}" for e in w.errors]
            online += w.online
    bytes_total = sum(f.size for _i, f in plan)
    out.event(
        "plan", f"{len(plan)} files, {_human(bytes_total)}",
        bytes_total=bytes_total, files_total=len(plan), online_only=online,
    )  # fmt: skip

    progress = Progress(out, stopper, bytes_total, len(plan))
    copied = skipped = 0
    copied_bytes = 0
    folders: dict[str, str] = {}
    made: dict[tuple[str, str], Path] = {}
    if plan:
        out.step("Copying your files")
    for item, entry in plan:
        top = dest_of[item]
        folders[item] = str(top)
        progress.current = f"{label_of[item]}/{entry.rel}"
        progress.tick()
        before = progress.bytes_done
        try:
            rel_dir, _, name = entry.rel.rpartition("/")
            key = (item, rel_dir)
            folder = made.get(key)
            if folder is None:
                top.mkdir(parents=True, exist_ok=True)
                folder = top
                for part in rel_dir.split("/") if rel_dir else []:
                    folder = ensure_dir(folder, part)
                made[key] = folder
            status, _path = place_file(entry.path, folder, name, entry.size, entry.mtime_ns, progress)
            progress.bytes_done = before + entry.size
            if status == "copied":
                copied += 1
                copied_bytes += entry.size
            else:
                skipped += 1
        except Cancelled:
            raise
        except (OSError, Failure):
            problems.append(progress.current)
            progress.bytes_done = before + entry.size
        progress.files_done += 1
    if plan:
        progress.current = ""
        progress.tick(force=True)

    bookmark_files = []
    if "bookmarks" in items:
        profiles = browser_profiles(profile)
        if profiles:
            out.step("Saving your bookmarks")
        target_dir = None
        for browser, profile_name, path in profiles:
            stopper.check()
            try:
                tree = read_bookmarks(browser, path)
            except (OSError, ValueError, sqlite3.Error):
                problems.append(f"{browser} bookmarks ({profile_name})")
                continue
            count = count_links(tree)
            if not count:
                continue
            if target_dir is None:
                xdg["XDG_DOCUMENTS_DIR"].mkdir(parents=True, exist_ok=True)
                target_dir = ensure_dir(xdg["XDG_DOCUMENTS_DIR"], BOOKMARKS_FOLDER)
            label = (
                browser
                if profile_name in ("Default", "default", "default-release")
                else f"{browser} - {profile_name}"
            )
            _status, written = place_text(target_dir, _safe_name(label) + ".html", bookmarks_html(tree))
            bookmark_files.append(str(written))
            out.event("bookmarks", f"{browser} bookmarks ({count}) saved to {written}",
                      browser=browser, profile=profile_name, count=count, path=str(written))  # fmt: skip
        if target_dir is not None:
            folders["bookmarks"] = str(target_dir)

    if "wallpaper" in items:
        image = wallpaper_file(profile)
        if image is not None:
            stopper.check()
            try:
                with open(image, "rb") as f:
                    magic = f.read(8)
                ext = (
                    ".png" if magic.startswith(b"\x89PNG") else ".bmp" if magic.startswith(b"BM") else ".jpg"
                )
                pictures = xdg["XDG_PICTURES_DIR"]
                pictures.mkdir(parents=True, exist_ok=True)
                folder = ensure_dir(pictures, "Wallpapers")
                st = image.stat()
                _status, placed = place_file(str(image), folder, "previous-wallpaper" + ext, st.st_size,
                                             st.st_mtime_ns)  # fmt: skip
                applied = set_wallpaper(placed)
                folders["wallpaper"] = str(folder)
                out.event(
                    "wallpaper",
                    "Your Windows wallpaper is now your desktop background." if applied
                    else f"Your Windows wallpaper is saved as {placed}.",
                    path=str(placed), applied=applied,
                )  # fmt: skip
            except (OSError, Failure):
                problems.append("Wallpaper")

    if problems or online:
        out.event(
            "problems",
            f"{len(problems)} file(s) could not be read" + (f", {online} only in OneDrive" if online else "")
            + "".join(f"\n  {p}" for p in problems[:20]),
            count=len(problems), files=problems[:50], online_only=online,
        )  # fmt: skip
    total = copied + skipped
    text = f"Done: {copied} file(s) copied ({_human(copied_bytes)})"
    if skipped:
        text += f", {skipped} already there"
    if bookmark_files:
        text += f", bookmarks from {len(bookmark_files)} browser profile(s)"
    out.event(
        "done", text + ".", copied=copied, skipped=skipped, failed=len(problems), files=total,
        bytes_copied=copied_bytes, folders=folders, bookmark_files=bookmark_files,
    )  # fmt: skip
    return EXIT_OK


# ---- Running as root: mount, then copy as the user --------------------------------


@dataclass
class Target:
    name: str
    uid: int
    gid: int
    home: Path


def target_user() -> Target:
    """The desktop user the copy is for: PKEXEC_UID (or SUDO_UID) under root."""
    import pwd

    uid = os.environ.get("PKEXEC_UID") or os.environ.get("SUDO_UID")
    if not uid or not uid.isdigit() or int(uid) == 0:
        raise Failure("run this as your own user (it asks for your password when it needs to)")
    entry = pwd.getpwuid(int(uid))
    return Target(entry.pw_name, entry.pw_uid, entry.pw_gid, Path(entry.pw_dir))


def user_command(target: Target, args: list[str]) -> list[str]:
    """This command again, as the user, in their session (for the wallpaper)."""
    package_dir = str(Path(__file__).resolve().parent.parent)
    runtime = f"/run/user/{target.uid}"
    boot = "import sys; sys.path.insert(0, sys.argv.pop(1)); from klevix_cli.__main__ import main; sys.exit(main(sys.argv[1:]))"
    env = [
        "PATH=/usr/local/bin:/usr/bin:/bin",
        f"HOME={target.home}",
        f"USER={target.name}",
        f"LOGNAME={target.name}",
        f"XDG_RUNTIME_DIR={runtime}",
        f"DBUS_SESSION_BUS_ADDRESS=unix:path={runtime}/bus",
        "LC_ALL=C.UTF-8",
        "NO_COLOR=1",
    ]
    python = sys.executable or "/usr/bin/python3"
    return [
        "runuser",
        "-u",
        target.name,
        "--",
        "env",
        "-i",
        *env,
        python,
        "-I",
        "-c",
        boot,
        package_dir,
        *args,
    ]


def ntfs_partition(device: str) -> dict:
    for part in partitions():
        if part["device"] == device:
            if part["fstype"] == "bitlocker":
                raise Failure(LOCKED)
            return part
    raise Failure(f"{device} is not a Windows (NTFS) drive on this computer")


def copy_as_root(args, out: Output, items: list[str]) -> int:
    target = target_user()
    mounted = None
    child_proc = None

    def forward(signum, frame):
        if child_proc is not None and child_proc.poll() is None:
            child_proc.send_signal(signal.SIGTERM)

    signal.signal(signal.SIGTERM, forward)
    signal.signal(signal.SIGHUP, forward)
    signal.signal(signal.SIGINT, forward)
    try:
        if args.device:
            part = ntfs_partition(args.device)
            if part["mountpoint"]:
                source = part["mountpoint"]
            else:
                out.step("Opening the Windows drive (read-only)")
                mounted = mount_readonly(args.device, target.uid, target.gid)
                source = str(mounted)
        else:
            source = args.source_dir
        cmd = ["--json"] if out.json else []
        cmd += ["migrate", "copy", "--source-dir", source, "--items", ",".join(items)]
        if args.user:
            cmd += ["--user", args.user]
        if args.watch_cancel:
            cmd.append("--watch-cancel")
        child_proc = subprocess.Popen(user_command(target, cmd), cwd="/")
        while True:
            try:
                return child_proc.wait()
            except InterruptedError:
                continue
    finally:
        if child_proc is not None and child_proc.poll() is None:
            child_proc.terminate()
            with contextlib.suppress(subprocess.TimeoutExpired):
                child_proc.wait(timeout=30)
        if mounted is not None:
            unmount(mounted)


def cmd_copy(args, out: Output) -> int:
    items = _parse_items(args.items)
    if bool(args.device) == bool(args.source_dir):
        raise Failure("choose a drive (--device) or a folder (--source-dir)")
    if args.device and not args.user:
        raise Failure("choose the Windows user to copy from (--user)")
    if _is_root():
        return copy_as_root(args, out, items)
    if args.device:
        part = ntfs_partition(args.device)
        if not part["mountpoint"]:
            raise Failure("opening a Windows drive needs administrator rights; run this with pkexec or sudo")
        source = Path(part["mountpoint"])
    else:
        source = Path(args.source_dir)
    home = Path(os.path.expanduser("~"))
    stopper = Stopper(home, args.watch_cancel)
    stopper.install()
    try:
        return copy_as_user(out, source, args.user, items, home, stopper)
    except Cancelled:
        if stopper.file is not None:
            with contextlib.suppress(OSError):
                stopper.file.write_text("")
        out.event("cancelled", "Stopped. Everything copied so far is kept; start again to continue.")
        return EXIT_FAILED


def command(args, out: Output) -> int:
    if args.action == "scan":
        return cmd_scan(args, out)
    return cmd_copy(args, out)


def add_parser(sub) -> None:
    import argparse

    p = sub.add_parser("migrate", help="bring files, bookmarks and the wallpaper over from Windows")
    actions = p.add_subparsers(dest="action", metavar="action", required=True)
    s = actions.add_parser("scan", help="find Windows drives, users and what can be copied")
    s.add_argument("--source-dir", metavar="PATH", help="look at a folder instead (a backup, a USB drive)")
    s.add_argument("--drives-only", action="store_true", help="only list the Windows drives (quick)")
    s.set_defaults(func=command)
    c = actions.add_parser("copy", help="copy from a Windows drive or a folder into your folders")
    c.add_argument("--device", metavar="DEV", help="the Windows partition, for example /dev/nvme0n1p3")
    c.add_argument("--source-dir", metavar="PATH", help="a folder (a backup, a USB drive, a Windows drive)")
    c.add_argument("--user", metavar="WINUSER", help="the Windows user to copy from")
    c.add_argument(
        "--items", default="all",
        help=f"what to copy, comma separated: {', '.join(ITEMS)} or all (the default)",
    )  # fmt: skip
    c.add_argument("--watch-cancel", action="store_true", help=argparse.SUPPRESS)
    c.set_defaults(func=command)
