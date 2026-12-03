# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte

import json
import os
import sqlite3
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from klevix_cli import migrate
from klevix_cli.common import Output

WEBKIT_2024 = str((1_704_067_200 + migrate.WEBKIT_EPOCH) * 1_000_000)  # 2024-01-01

CHROME_BOOKMARKS = {
    "roots": {
        "bookmark_bar": {
            "type": "folder", "name": "Bookmarks bar", "date_added": WEBKIT_2024,
            "children": [
                {"type": "url", "name": "Klevix", "url": "https://klevix.klembyte.com/", "date_added": WEBKIT_2024},
                {"type": "folder", "name": "News & <stuff>", "children": [
                    {"type": "url", "name": "Example", "url": "https://example.org/?a=1&b=2"},
                ]},
            ],
        },
        "other": {"type": "folder", "name": "Other bookmarks", "children": [
            {"type": "url", "name": "", "url": "https://other.example/"},
        ]},
        "synced": {"type": "folder", "name": "Mobile bookmarks", "children": []},
    }
}  # fmt: skip


class Recorder(Output):
    def __init__(self):
        super().__init__(json_mode=True)
        self.events = []

    def event(self, event, text="", **data):
        self.events.append({"event": event, "message": text, **data})

    def of(self, kind):
        return [e for e in self.events if e["event"] == kind]


def make_places(path: Path) -> None:
    con = sqlite3.connect(path)
    con.executescript(
        """
        CREATE TABLE moz_places (id INTEGER PRIMARY KEY, url TEXT, title TEXT);
        CREATE TABLE moz_bookmarks (id INTEGER PRIMARY KEY, type INTEGER, fk INTEGER, parent INTEGER,
                                    position INTEGER, title TEXT, dateAdded INTEGER, guid TEXT);
        INSERT INTO moz_places VALUES (1, 'https://www.mozilla.org/', 'Mozilla'),
                                      (2, 'place:sort=8', 'Recent'),
                                      (3, 'https://news.example/', 'News');
        INSERT INTO moz_bookmarks VALUES
            (1, 2, NULL, 0, 0, '', 0, 'root________'),
            (2, 2, NULL, 1, 0, 'menu', 0, 'menu________'),
            (3, 2, NULL, 1, 1, 'toolbar', 0, 'toolbar_____'),
            (4, 2, NULL, 1, 2, 'tags', 0, 'tags________'),
            (5, 2, NULL, 1, 3, 'unfiled', 0, 'unfiled_____'),
            (6, 1, 1, 3, 0, 'Mozilla', 1704067200000000, 'aaaaaaaaaaaa'),
            (7, 1, 2, 3, 1, 'Recent', 0, 'bbbbbbbbbbbb'),
            (8, 2, NULL, 2, 0, 'Reading', 0, 'cccccccccccc'),
            (9, 1, 3, 8, 0, 'News', 0, 'dddddddddddd'),
            (10, 3, NULL, 8, 1, NULL, 0, 'eeeeeeeeeeee');
        """
    )
    con.commit()
    con.close()


def write(path: Path, data: bytes | str, mtime: int | None = None) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    if isinstance(data, str):
        data = data.encode()
    path.write_bytes(data)
    if mtime is not None:
        os.utime(path, (mtime, mtime))
    return path


def make_windows(root: Path) -> Path:
    """A small Windows drive with one real user."""
    (root / "Windows/System32").mkdir(parents=True)
    users = root / "Users"
    for skipped in ("Public", "Default", "Default User", "defaultuser0"):
        (users / skipped / "Documents").mkdir(parents=True)
    write(users / "desktop.ini", "[.ShellClassInfo]")
    anna = users / "Anna"
    write(anna / "Documents/letter.txt", "Dear Klevix", 1_700_000_000)
    write(anna / "Documents/Taxes/2025.pdf", b"%PDF" + b"x" * 100, 1_700_000_000)
    write(anna / "Documents/desktop.ini", "[.ShellClassInfo]")
    write(anna / "Desktop/todo.txt", "buy milk", 1_700_000_000)
    write(anna / "Desktop/Firefox.lnk", b"L\x00\x00\x00")
    write(anna / "OneDrive/Pictures/holiday.jpg", b"\xff\xd8" + b"p" * 50, 1_700_000_000)
    (anna / "Music").mkdir()
    write(anna / "AppData/Local/Google/Chrome/User Data/Default/Bookmarks", json.dumps(CHROME_BOOKMARKS))
    make_places_dir = anna / "AppData/Roaming/Mozilla/Firefox/Profiles/abcd1234.default-release"
    make_places_dir.mkdir(parents=True)
    make_places(make_places_dir / "places.sqlite")
    write(
        anna / "AppData/Roaming/Microsoft/Windows/Themes/TranscodedWallpaper",
        b"\xff\xd8\xff\xe0wall",
        1_700_000_000,
    )
    return anna


class ScanTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name, "C")
        self.anna = make_windows(self.root)

    def tearDown(self):
        self.tmp.cleanup()

    def test_users_skip_system_profiles(self):
        self.assertEqual([p.name for p in migrate.windows_users(self.root)], ["Anna"])

    def test_no_windows_folder_means_no_users(self):
        other = Path(self.tmp.name, "D")
        (other / "Users/Bob").mkdir(parents=True)
        self.assertEqual(migrate.windows_users(other), [])

    def test_scan_reports_folders_bookmarks_and_wallpaper(self):
        out = Recorder()
        self.assertEqual(migrate.scan_folder(out, self.root), 1)
        self.assertEqual(out.of("drive")[0]["state"], "ready")
        self.assertEqual([u["name"] for u in out.of("user")], ["Anna"])
        folders = {f["item"]: f for f in out.of("folder")}
        self.assertEqual(folders["documents"]["files"], 2)  # desktop.ini left out
        self.assertEqual(folders["documents"]["bytes"], len("Dear Klevix") + 104)
        self.assertEqual(folders["desktop"]["files"], 1)  # the shortcut left out
        self.assertEqual(folders["pictures"]["files"], 1)  # from OneDrive
        self.assertEqual(folders["music"]["files"], 0)
        self.assertEqual(folders["videos"]["paths"], [])
        marks = {b["browser"]: b["count"] for b in out.of("bookmarks")}
        self.assertEqual(marks, {"Chrome": 3, "Firefox": 2})
        self.assertEqual(out.of("wallpaper")[0]["bytes"], 8)

    def test_plain_folder_is_one_source(self):
        backup = Path(self.tmp.name, "USB")
        write(backup / "documents/cv.odt", "cv")
        write(backup / "Photos/x.jpg", "x")
        out = Recorder()
        migrate.scan_folder(out, backup)
        self.assertEqual(out.of("drive")[0]["state"], "folder")
        self.assertEqual(out.of("user")[0]["name"], "USB")
        folders = {f["item"]: f["files"] for f in out.of("folder")}
        self.assertEqual(folders["documents"], 1)
        self.assertEqual(folders["pictures"], 0)

    def test_resolve_profile(self):
        self.assertEqual(migrate.resolve_profile(self.root, "anna"), self.anna)
        with self.assertRaises(migrate.Failure):
            migrate.resolve_profile(self.root, "Nobody")
        with self.assertRaises(migrate.Failure):
            migrate.resolve_profile(self.root, "..")

    def test_parse_lsblk(self):
        text = json.dumps({"blockdevices": [{
            "path": "/dev/nvme0n1", "fstype": None, "size": 512, "mountpoints": [None], "type": "disk",
            "children": [
                {"path": "/dev/nvme0n1p1", "fstype": "vfat", "size": 1, "mountpoints": ["/boot/efi"]},
                {"path": "/dev/nvme0n1p3", "fstype": "ntfs", "label": "Windows", "size": 500,
                 "mountpoints": [None]},
                {"path": "/dev/nvme0n1p4", "fstype": "BitLocker", "size": 9, "mountpoints": [None]},
                {"path": "/dev/nvme0n1p5", "fstype": "ntfs", "size": 3, "mountpoints": ["/media/data"]},
            ]}]})  # fmt: skip
        parts = migrate.parse_lsblk(text)
        self.assertEqual([p["device"] for p in parts], ["/dev/nvme0n1p3", "/dev/nvme0n1p4", "/dev/nvme0n1p5"])
        self.assertEqual(parts[0]["label"], "Windows")
        self.assertEqual(parts[1]["fstype"], "bitlocker")
        self.assertEqual(parts[2]["mountpoint"], "/media/data")
        self.assertEqual(migrate.parse_lsblk("not json"), [])

    def test_parse_lsblk_asks_blkid_without_udev(self):
        text = json.dumps(
            {"blockdevices": [{"path": "/dev/loop0", "fstype": None, "size": 64, "mountpoints": []}]}
        )
        self.assertEqual(migrate.parse_lsblk(text), [])
        parts = migrate.parse_lsblk(text, probe=lambda dev: ("ntfs", "Windows"))
        self.assertEqual((parts[0]["device"], parts[0]["label"]), ("/dev/loop0", "Windows"))


class BookmarkTests(unittest.TestCase):
    def test_chrome_json_to_html(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = write(Path(tmp, "Bookmarks"), json.dumps(CHROME_BOOKMARKS))
            tree = migrate.read_chromium(path)
        self.assertEqual([f["title"] for f in tree], ["Bookmarks bar", "Other bookmarks"])
        self.assertEqual(migrate.count_links(tree), 3)
        page = migrate.bookmarks_html(tree)
        self.assertTrue(page.startswith("<!DOCTYPE NETSCAPE-Bookmark-file-1>"))
        self.assertIn('<H3 ADD_DATE="1704067200" PERSONAL_TOOLBAR_FOLDER="true">Bookmarks bar</H3>', page)
        self.assertIn('<A HREF="https://klevix.klembyte.com/" ADD_DATE="1704067200">Klevix</A>', page)
        self.assertIn("News &amp; &lt;stuff&gt;", page)
        self.assertIn('HREF="https://example.org/?a=1&amp;b=2"', page)
        # A link without a name shows its address.
        self.assertIn('<A HREF="https://other.example/">https://other.example/</A>', page)
        self.assertEqual(page.count("<DL><p>"), page.count("</DL><p>"))

    def test_firefox_places_to_html(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp, "places.sqlite")
            make_places(path)
            before = path.read_bytes()
            tree = migrate.read_firefox(path)
            self.assertEqual(path.read_bytes(), before)  # read from a copy
        self.assertEqual([f["title"] for f in tree], ["Bookmarks toolbar", "Bookmarks menu"])
        self.assertEqual(migrate.count_links(tree), 2)  # place: queries and tags left out
        page = migrate.bookmarks_html(tree)
        self.assertIn('PERSONAL_TOOLBAR_FOLDER="true">Bookmarks toolbar</H3>', page)
        self.assertIn('<A HREF="https://www.mozilla.org/" ADD_DATE="1704067200">Mozilla</A>', page)
        self.assertIn("<H3>Reading</H3>", page)
        self.assertNotIn("place:", page)


class PlacementTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def test_candidates(self):
        names = migrate.candidates("report.final.pdf")
        self.assertEqual([next(names) for _ in range(3)],
                         ["report.final.pdf", "report.final (2).pdf", "report.final (3).pdf"])  # fmt: skip
        names = migrate.candidates("README")
        self.assertEqual([next(names) for _ in range(2)], ["README", "README (2)"])

    def test_conflict_gets_a_new_name_and_nothing_is_overwritten(self):
        src = write(self.base / "src/a.txt", "from windows", 1_700_000_000)
        dest = self.base / "dest"
        write(dest / "a.txt", "mine", 1_600_000_000)
        st = src.stat()
        status, path = migrate.place_file(str(src), dest, "a.txt", st.st_size, st.st_mtime_ns)
        self.assertEqual((status, path.name), ("copied", "a (2).txt"))
        self.assertEqual((dest / "a.txt").read_text(), "mine")
        self.assertEqual(path.read_text(), "from windows")
        self.assertEqual(int(path.stat().st_mtime), 1_700_000_000)
        # Again: the copy is found under its "(2)" name and skipped.
        status, path = migrate.place_file(str(src), dest, "a.txt", st.st_size, st.st_mtime_ns)
        self.assertEqual((status, path.name), ("skipped", "a (2).txt"))
        self.assertEqual(sorted(p.name for p in dest.iterdir()), ["a (2).txt", "a.txt"])

    def test_identical_file_is_skipped(self):
        src = write(self.base / "src/b.txt", "same", 1_700_000_000)
        dest = self.base / "dest"
        write(dest / "b.txt", "same", 1_700_000_001)  # within FAT's 2 seconds
        st = src.stat()
        self.assertEqual(
            migrate.place_file(str(src), dest, "b.txt", st.st_size, st.st_mtime_ns)[0], "skipped"
        )

    def test_folder_name_taken_by_a_file(self):
        write(self.base / "Taxes", "a file")
        made = migrate.ensure_dir(self.base, "Taxes")
        self.assertEqual(made.name, "Taxes (2)")
        self.assertEqual(migrate.ensure_dir(self.base, "Taxes (2)"), made)

    def test_generated_text_is_not_duplicated(self):
        self.assertEqual(migrate.place_text(self.base, "x.html", "one")[0], "copied")
        self.assertEqual(migrate.place_text(self.base, "x.html", "one")[0], "skipped")
        status, path = migrate.place_text(self.base, "x.html", "two")
        self.assertEqual((status, path.name), ("copied", "x (2).html"))

    def test_user_dirs(self):
        home = self.base / "home"
        write(home / ".config/user-dirs.dirs",
              '# comment\nXDG_DOCUMENTS_DIR="$HOME/Dokumente"\nXDG_MUSIC_DIR="$HOME/"\n'
              'XDG_PICTURES_DIR="/data/pics"\n')  # fmt: skip
        dirs = migrate.read_user_dirs(home)
        self.assertEqual(dirs["XDG_DOCUMENTS_DIR"], home / "Dokumente")
        self.assertEqual(dirs["XDG_MUSIC_DIR"], home / "Music")  # $HOME itself is ignored
        self.assertEqual(dirs["XDG_PICTURES_DIR"], Path("/data/pics"))
        self.assertEqual(dirs["XDG_DOWNLOAD_DIR"], home / "Downloads")

    def test_parse_items(self):
        self.assertEqual(migrate._parse_items("pictures,documents"), ["documents", "pictures"])
        self.assertEqual(migrate._parse_items("all"), migrate.ITEMS)
        with self.assertRaises(migrate.Failure):
            migrate._parse_items("documents,registry")


class CopyTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.root = base / "C"
        self.anna = make_windows(self.root)
        self.home = base / "home"
        self.home.mkdir()
        self.stopper = migrate.Stopper(self.home, watch=True)
        patcher = mock.patch.object(migrate, "set_wallpaper", return_value=False)  # no desktop here
        patcher.start()
        self.addCleanup(patcher.stop)

    def tearDown(self):
        self.tmp.cleanup()

    def copy(self, items="all"):
        out = Recorder()
        code = migrate.copy_as_user(
            out, self.root, "Anna", migrate._parse_items(items), self.home, self.stopper
        )
        self.assertEqual(code, 0)
        return out

    def test_copy_then_resume(self):
        write(self.home / "Documents/letter.txt", "my own letter")
        out = self.copy()
        done = out.of("done")[0]
        self.assertEqual(done["copied"], 4)
        self.assertEqual(done["skipped"], 0)
        self.assertEqual(out.of("plan")[0]["files_total"], 4)
        self.assertEqual((self.home / "Documents/letter.txt").read_text(), "my own letter")
        self.assertEqual((self.home / "Documents/letter (2).txt").read_text(), "Dear Klevix")
        self.assertTrue((self.home / "Documents/Taxes/2025.pdf").is_file())
        self.assertFalse((self.home / "Documents/desktop.ini").exists())
        self.assertTrue((self.home / "Pictures/holiday.jpg").is_file())
        self.assertFalse((self.home / "Desktop/Firefox.lnk").exists())
        marks = sorted(p.name for p in (self.home / "Documents/Imported bookmarks").iterdir())
        self.assertEqual(marks, ["Chrome.html", "Firefox.html"])
        wall = self.home / "Pictures/Wallpapers/previous-wallpaper.jpg"
        self.assertTrue(wall.is_file())
        self.assertFalse(out.of("wallpaper")[0]["applied"])
        last = out.of("progress")[-1]
        self.assertEqual((last["files_done"], last["bytes_done"]), (4, last["bytes_total"]))
        self.assertFalse(list(self.home.rglob("*.klevix-part")))

        # A second run copies nothing new and makes no duplicates.
        again = self.copy()
        self.assertEqual(again.of("done")[0]["copied"], 0)
        self.assertEqual(again.of("done")[0]["skipped"], 4)
        self.assertEqual(
            sorted(p.name for p in (self.home / "Documents/Imported bookmarks").iterdir()), marks
        )
        self.assertEqual(len(list((self.home / "Pictures/Wallpapers").iterdir())), 1)

    def test_only_chosen_items(self):
        self.copy("desktop")
        self.assertTrue((self.home / "Desktop/todo.txt").is_file())
        self.assertFalse((self.home / "Documents").exists())
        self.assertFalse((self.home / "Pictures").exists())

    def test_cancel_file_stops_the_copy(self):
        write(self.home / ".local/share/klevix/migrate-cancel", "cancel")
        os.environ.pop("XDG_DATA_HOME", None)
        with self.assertRaises(migrate.Cancelled):
            self.copy()

    def test_links_are_not_followed(self):
        secret = write(Path(self.tmp.name, "secret.txt"), "private")
        try:
            os.symlink(secret, self.anna / "Documents/link.txt")
            os.symlink(secret.parent, self.anna / "Documents/linkdir", target_is_directory=True)
        except (OSError, NotImplementedError):
            self.skipTest("symbolic links are not available here")
        self.copy("documents")
        self.assertFalse((self.home / "Documents/link.txt").exists())
        self.assertFalse((self.home / "Documents/linkdir").exists())
        self.assertFalse((self.home / "Documents/secret.txt").exists())

    def test_link_planted_in_the_home_is_not_written_through(self):
        outside = Path(self.tmp.name, "outside.txt")
        write(outside, "untouched")
        (self.home / "Desktop").mkdir()
        try:
            os.symlink(outside, self.home / "Desktop/todo.txt")
        except (OSError, NotImplementedError):
            self.skipTest("symbolic links are not available here")
        self.copy("desktop")
        self.assertEqual(outside.read_text(), "untouched")
        self.assertEqual((self.home / "Desktop/todo (2).txt").read_text(), "buy milk")


if __name__ == "__main__":
    unittest.main()
