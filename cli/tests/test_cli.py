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


UFW_NUMBERED = """Status: active

     To                         Action      From
     --                         ------      ----
[ 1] 22/tcp                     ALLOW IN    Anywhere
[ 2] 3389/tcp                   ALLOW IN    10.0.0.0/8                 # Remote desktop
[ 3] 3389/tcp                   ALLOW IN    203.0.113.7                # Remote desktop
[ 4] 33890/tcp                  ALLOW IN    Anywhere
[ 5] 22/tcp (v6)                ALLOW IN    Anywhere (v6)
[ 6] 3389/tcp (v6)              ALLOW IN    fe80::/10                  # Remote desktop
"""


class RemoteDesktopTests(unittest.TestCase):
    def test_finds_every_rdp_rule_and_only_those(self):
        from klevix_cli.remote_desktop import _rdp_rule_numbers

        self.assertEqual(_rdp_rule_numbers(UFW_NUMBERED), [2, 3, 6])

    def test_lists_allowed_rdp_sources(self):
        from klevix_cli.remote_desktop import _rdp_sources

        status = (
            "Status: active\n\n"
            "To                         Action      From\n"
            "--                         ------      ----\n"
            "22/tcp                     ALLOW       192.168.0.0/16\n"
            "3389/tcp                   ALLOW       192.168.0.0/16             # Remote desktop\n"
            "3389/tcp                   ALLOW       203.0.113.7                # Remote desktop\n"
            "3389/tcp (v6)              ALLOW       fe80::/10                  # Remote desktop\n"
        )
        self.assertEqual(_rdp_sources(status), ["192.168.0.0/16", "203.0.113.7", "fe80::/10"])

    def test_log_keeps_sign_in_lines_and_drops_noise(self):
        from klevix_cli.remote_desktop import log_lines

        journal = (
            "2026-12-04T00:52:40+01:00 vm krdpserver[7042]: requestPassword: Failed to read password of luciano\n"
            "2026-12-04T00:52:44+01:00 vm krdpserver[7042]: org.kde.krdp: Unable to check file descriptor\n"
            "2026-12-04T00:52:45+01:00 vm krdpserver[7042]: qt.core.qobject.connect: invalid nullptr parameter\n"
            "2026-12-04T00:52:45+01:00 vm krdpserver[7042]: [WARN] server supports only NLA Security\n"
            "2026-12-04T00:52:45+01:00 vm krdpserver[7042]: frame 12 encoded\n"
        )
        lines = log_lines(journal)
        self.assertEqual(len(lines), 2)
        self.assertIn("Failed to read password of luciano", lines[0])
        self.assertIn("only NLA Security", lines[1])
        self.assertEqual(len(log_lines("x error\n" * 100, limit=60)), 60)


class PrivacyTests(unittest.TestCase):
    def test_config_defaults_to_off_and_round_trips(self):
        from klevix_cli import privacy

        with tempfile.TemporaryDirectory() as tmp:
            conf = Path(tmp) / "privacy.conf"
            self.assertEqual(privacy.read_config(conf), {"telemetry": False, "crash_reports": False})
            privacy.write_config({"telemetry": True, "crash_reports": False}, conf)
            self.assertEqual(privacy.read_config(conf), {"telemetry": True, "crash_reports": False})
            self.assertIn("crash-reports=off", conf.read_text())

    def test_scrub_removes_personal_data(self):
        from klevix_cli import privacy

        text = privacy.scrub("#0 crash in /home/alice/.local/lib/x.so from 192.168.1.20 and fe80::1:2:3")
        self.assertNotIn("alice", text)
        self.assertNotIn("192.168.1.20", text)
        self.assertNotIn("fe80::1:2:3", text)
        self.assertIn("/home/USER/.local/lib/x.so", text)


class UpdateSettingsTests(unittest.TestCase):
    def test_update_mode_defaults_to_notify(self):
        from klevix_cli.__main__ import read_update_mode

        with tempfile.TemporaryDirectory() as tmp:
            conf = Path(tmp) / "updates.conf"
            self.assertEqual(read_update_mode(conf), "notify")
            conf.write_text("mode=auto\n")
            self.assertEqual(read_update_mode(conf), "auto")
            conf.write_text("mode=sometimes\n")
            self.assertEqual(read_update_mode(conf), "notify")


class FirewallTests(unittest.TestCase):
    def test_reads_ufw_enabled_flag(self):
        from klevix_cli.firewall import firewall_active

        with tempfile.TemporaryDirectory() as tmp:
            conf = Path(tmp) / "ufw.conf"
            conf.write_text("# comment\nENABLED=yes\nLOGLEVEL=low\n")
            self.assertTrue(firewall_active(conf))
            conf.write_text("ENABLED=no\n")
            self.assertFalse(firewall_active(conf))
            self.assertFalse(firewall_active(Path(tmp) / "missing"))


class UpdateSafetyTests(unittest.TestCase):
    def test_spots_klevix_packages_an_update_would_remove(self):
        from klevix_cli.__main__ import removed_klevix_packages

        simulation = (
            "Inst kwin-wayland [4:6.3.6-1] (4:6.4.0-1 Debian:13)\n"
            "Remv klevix-kwin-rounded-corners [1.0]\n"
            "Remv klevix-desktop [1.0]\n"
            "Remv libfoo1 [2.0]\n"
        )
        self.assertEqual(
            removed_klevix_packages(simulation), ["klevix-kwin-rounded-corners", "klevix-desktop"]
        )

    def test_reads_store_app_lists_of_every_user(self):
        from klevix_cli.__main__ import store_app_ids

        with tempfile.TemporaryDirectory() as tmp:
            for user, text in (("ann", "com.example.Notes\n"), ("bob", "org.example.Paint\nbad id;rm\n")):
                listing = Path(tmp) / user / ".local/share/klevix/store-apps"
                listing.parent.mkdir(parents=True)
                listing.write_text(text)
            self.assertEqual(store_app_ids(Path(tmp)), {"com.example.Notes", "org.example.Paint"})


class CrashReportTests(unittest.TestCase):
    def test_signal_names(self):
        from klevix_cli.privacy import signal_name

        self.assertEqual(signal_name(11), "SIGSEGV")
        self.assertEqual(signal_name("6"), "SIGABRT")
        self.assertEqual(signal_name("SIGBUS"), "SIGBUS")
        self.assertEqual(signal_name(None), "crash")

    def test_scrub_compressed_ipv6_and_media_paths(self):
        from klevix_cli import privacy

        text = privacy.scrub(
            "peer fe80::1 and 2001:db8::5 at /media/carol/usb and /run/media/carol/x 12:30:45"
        )
        self.assertNotIn("fe80::1", text)
        self.assertNotIn("2001:db8::5", text)
        self.assertNotIn("carol", text)
        self.assertIn("12:30:45", text)
