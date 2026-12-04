# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte

import json
import os
import pwd
import stat
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from klevix_cli import rdp_password


def _entry(home: Path) -> pwd.struct_passwd:
    return pwd.struct_passwd(("luciano", "x", os.geteuid(), os.getegid(), "", str(home), "/bin/bash"))


@unittest.skipUnless(hasattr(os, "geteuid"), "POSIX only")
class RdpPasswordTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = Path(self.tmp.name)
        self.state = self.home / "state.json"
        patcher = mock.patch.object(rdp_password, "STATE", self.state)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.addCleanup(self.tmp.cleanup)

    def _on_with_kde_settings(self):
        config = self.home / rdp_password.KRDP_CONFIG
        config.parent.mkdir(parents=True)
        config.write_text("[General]\nAutostart=true\nListenPort=3389\n")

    def _run(self, password: bytes, environ=None):
        env = {"PAM_TYPE": "auth", "PAM_USER": "luciano"} if environ is None else environ
        with mock.patch.object(rdp_password.pwd, "getpwnam", return_value=_entry(self.home)):
            return rdp_password.run(env, password)

    def test_nt_hash_known_values(self):
        # MS-NLMP 4.2.2.1.2 ("Password"), and the empty password.
        self.assertEqual(rdp_password.nt_hash("Password"), "a4f49c406510bdcab6824ee7c30fd852")
        self.assertEqual(rdp_password.nt_hash(""), "31d6cfe0d16ae931b73c59d7e0c089c0")
        # Longer than one MD4 block, and not ASCII.
        self.assertEqual(len(rdp_password.nt_hash("wachtwoord-é€-" * 10)), 32)

    def test_sam_text_has_one_line_per_spelling(self):
        lines = rdp_password.sam_text("Luciano", "Password").splitlines()
        self.assertEqual([line.split(":")[0] for line in lines], ["Luciano", "luciano", "LUCIANO"])
        for line in lines:
            self.assertTrue(line.endswith(":::a4f49c406510bdcab6824ee7c30fd852:::"))
            self.assertEqual(line.count(":"), 6)

    def test_writes_the_hash_when_remote_desktop_is_on(self):
        self._on_with_kde_settings()
        self.assertEqual(self._run(b"Password\0"), 0)
        sam = self.home / rdp_password.SAM
        self.assertEqual(sam.read_text(), rdp_password.sam_text("luciano", "Password"))
        self.assertEqual(stat.S_IMODE(sam.stat().st_mode), 0o600)

    def test_klevix_state_file_counts_as_on(self):
        self.state.write_text(json.dumps({"allowed": [], "headless": False, "user": "luciano"}))
        self._run(b"Password\0")
        self.assertTrue((self.home / rdp_password.SAM).exists())

    def test_state_file_of_another_user_does_not_count(self):
        self.state.write_text(json.dumps({"allowed": [], "headless": False, "user": "someone"}))
        self._run(b"Password\0")
        self.assertFalse((self.home / rdp_password.SAM).exists())

    def test_nothing_is_written_when_remote_desktop_is_off(self):
        config = self.home / rdp_password.KRDP_CONFIG
        config.parent.mkdir(parents=True)
        config.write_text("[General]\nAutostart=false\n")
        self._run(b"Password\0")
        self.assertFalse((self.home / rdp_password.SAM).exists())

    def test_a_new_password_replaces_the_old_hash(self):
        self._on_with_kde_settings()
        self._run(b"old\0")
        self._run(b"new-password\0")
        self.assertEqual(
            (self.home / rdp_password.SAM).read_text(),
            rdp_password.sam_text("luciano", "new-password"),
        )

    def test_other_pam_phases_and_empty_passwords_are_ignored(self):
        self._on_with_kde_settings()
        self._run(b"Password\0", {"PAM_TYPE": "open_session", "PAM_USER": "luciano"})
        self._run(b"\0", {"PAM_TYPE": "auth", "PAM_USER": "luciano"})
        self._run(b"Password\0", {"PAM_TYPE": "auth"})
        self.assertFalse((self.home / rdp_password.SAM).exists())

    def test_a_link_in_place_of_the_file_is_not_followed(self):
        self._on_with_kde_settings()
        outside = self.home / "outside"
        outside.write_text("keep")
        sam = self.home / rdp_password.SAM
        sam.parent.mkdir(parents=True, exist_ok=True)
        (sam.parent / (sam.name + ".new")).symlink_to(outside)
        self._run(b"Password\0")
        self.assertEqual(outside.read_text(), "keep")
        self.assertFalse(sam.is_symlink())

    def test_main_never_fails(self):
        with mock.patch.object(rdp_password, "run", side_effect=RuntimeError("boom")):
            self.assertEqual(rdp_password.main(), 0)


if __name__ == "__main__":
    unittest.main()
