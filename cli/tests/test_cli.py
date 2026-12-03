# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte

import json
import tempfile
import unittest
from pathlib import Path

from klevix_cli import doctor, snapshots
from klevix_cli.__main__ import main
from klevix_cli.common import version_string

SNAPPER_JSON = json.dumps(
    {
        "root": [
            {"number": 0, "type": "single", "description": "current"},
            {"number": 1, "type": "pre", "date": "2026-12-03 10:00:00", "description": "klevix update",
             "userdata": {"important": "yes"}},
            {"number": 2, "type": "post", "date": "2026-12-03 10:05:00", "description": "klevix update",
             "pre-number": 1},
        ]
    }
)  # fmt: skip


class SnapshotTests(unittest.TestCase):
    def test_parse_list_skips_the_current_system(self):
        snaps = snapshots.parse_list(SNAPPER_JSON)
        self.assertEqual([s.number for s in snaps], [1, 2])
        self.assertTrue(snaps[0].important)
        self.assertEqual(snaps[1].kind, "post")

    def test_missing_kernel_modules(self):
        with tempfile.TemporaryDirectory() as tmp:
            root, boot = Path(tmp, "snap"), Path(tmp, "boot")
            (root / "usr/lib/modules/6.12.1-amd64").mkdir(parents=True)
            boot.mkdir()
            for k in ("6.12.1-amd64", "6.12.5-amd64"):
                (boot / f"vmlinuz-{k}").touch()
            self.assertEqual(snapshots.missing_kernel_modules(root, boot), ["6.12.5-amd64"])

    def test_cached_kernel_package(self):
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp)
            (cache / "linux-image-6.12.5-amd64_6.12.5-1_amd64.deb").touch()
            self.assertIsNotNone(snapshots.cached_kernel_package("6.12.5-amd64", cache))
            self.assertIsNone(snapshots.cached_kernel_package("6.13.0-amd64", cache))


class OutputTests(unittest.TestCase):
    def test_version_string(self):
        self.assertEqual(version_string({"VERSION": "1.0-alpha1 (26.12)"}), "1.0-alpha1 (26.12)")

    def test_doctor_render_is_short_plain_text(self):
        report = {
            "version": "1.0-alpha1 (26.12)", "kernel": "6.12.1-amd64", "cpu": "Ryzen 7 (16 threads)",
            "gpu": ["NVIDIA GA104 [nvidia]"], "ram_mb": {"total": 15900, "used": 520},
            "disk_gb": {"total": 512, "free": 480}, "secure_boot": "on", "firmware": "UEFI",
            "session": "wayland", "lite_mode": False, "snapshots": 2, "failed_units": [],
        }  # fmt: skip
        text = doctor.render(report)
        self.assertEqual(len(text.splitlines()), 10)
        self.assertIn("Klevix:       1.0-alpha1 (26.12)", text)
        self.assertIn("Failed units: none", text)

    def test_no_command_prints_help(self):
        self.assertEqual(main([]), 0)


if __name__ == "__main__":
    unittest.main()
