# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""The per-user desktop migration (plasma-workspace env script), run in a fake HOME."""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "packages/klevix-theme/files/etc/xdg/plasma-workspace/env/01-klevix-migrate.sh"

KDEGLOBALS = """\
[General]
ColorScheme=BreezeDark
font[$e]=Noto Sans,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1
TerminalApplication=konsole

[Colors:View]
BackgroundNormal=35,38,41

[Icons]
Theme=breeze-dark

[KDE]
LookAndFeelPackage=org.kde.breezedark.desktop
SingleClick=true
widgetStyle=Breeze

[WM]
activeBackground=49,54,59
activeFont=Noto Sans,10,-1,5,700,0,0,0,0,0,0,0,0,0,0,1
"""

KCMINPUTRC = """\
[Keyboard]
RepeatDelay=250

[Mouse]
cursorTheme=Adwaita
X11LibInputXAccelProfileFlat=true
"""

KWINRC = """\
[Desktops]
Number=4

[org.kde.kdecoration2]
ButtonsOnLeft=M
library=org.kde.oxygen
theme=Oxygen
"""


@unittest.skipUnless(shutil.which("sh") and shutil.which("awk"), "needs sh and awk")
class MigrationTests(unittest.TestCase):
    def setUp(self):
        self.home = Path(tempfile.mkdtemp(prefix="klevix-home-"))
        self.addCleanup(shutil.rmtree, self.home)
        self.config = self.home / ".config"
        self.state = self.home / ".local/state/klevix"
        self.config.mkdir(parents=True)

    def run_script(self) -> dict[str, str]:
        """Source the script like startplasma does; return the environment afterwards."""
        env = {"HOME": str(self.home), "PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        out = subprocess.run(
            ["sh", "-c", '. "$0" && env', str(SCRIPT)], env=env, capture_output=True, text=True, check=True
        )
        self.assertEqual(out.stderr, "")
        return dict(line.split("=", 1) for line in out.stdout.splitlines() if "=" in line)

    def write(self, name: str, text: str) -> None:
        (self.config / name).write_text(text)

    def test_fresh_user_only_gets_the_stamp(self):
        self.run_script()
        self.assertEqual((self.state / "desktop-version").read_text(), "4\n")
        self.assertFalse((self.state / "backup-4").exists())

    def test_existing_user_gets_the_klevix_layout_and_keeps_their_settings(self):
        self.write("plasma-org.kde.plasma.desktop-appletsrc", "[Containments][1]\nplugin=org.kde.panel\n")
        self.write("plasmashellrc", "[PlasmaViews][Panel 1]\nfloating=0\n")
        self.write("kdeglobals", KDEGLOBALS)
        self.write("kcminputrc", KCMINPUTRC)
        self.write("kwinrc", KWINRC)
        self.write("plasmarc", "[Theme]\nname=oxygen\n\n[PlasmaToolTips]\nDelay=0.7\n")
        (self.config / "kdedefaults").mkdir()
        (self.config / "kdedefaults/kdeglobals").write_text("[General]\nColorScheme=BreezeLight\n")
        (self.config / "kxkbrc").write_text("[Layout]\nLayoutList=us,de\n")

        self.run_script()

        backup = self.state / "backup-4"
        self.assertFalse((self.config / "plasma-org.kde.plasma.desktop-appletsrc").exists())
        self.assertFalse((self.config / "plasmashellrc").exists())
        self.assertFalse((self.config / "kdedefaults").exists())
        self.assertTrue((backup / "plasma-org.kde.plasma.desktop-appletsrc").exists())
        self.assertTrue((backup / "kdedefaults/kdeglobals").exists())
        self.assertEqual((backup / "kdeglobals").read_text(), KDEGLOBALS)

        globals_ = (self.config / "kdeglobals").read_text()
        for gone in ("ColorScheme", "font[$e]", "Colors:View", "BackgroundNormal", "breeze-dark",
                     "LookAndFeelPackage", "widgetStyle", "activeBackground", "activeFont"):  # fmt: skip
            self.assertNotIn(gone, globals_)
        self.assertIn("TerminalApplication=konsole", globals_)
        self.assertIn("SingleClick=true", globals_)

        mouse = (self.config / "kcminputrc").read_text()
        self.assertNotIn("cursorTheme", mouse)
        self.assertIn("RepeatDelay=250", mouse)
        self.assertIn("X11LibInputXAccelProfileFlat=true", mouse)

        kwin = (self.config / "kwinrc").read_text()
        self.assertNotIn("library=", kwin)
        self.assertNotIn("theme=", kwin)
        self.assertIn("Number=4", kwin)
        self.assertIn("ButtonsOnLeft=M", kwin)

        plasma = (self.config / "plasmarc").read_text()
        self.assertNotIn("name=oxygen", plasma)
        self.assertIn("Delay=0.7", plasma)

        self.assertEqual((self.config / "kxkbrc").read_text(), "[Layout]\nLayoutList=us,de\n")
        self.assertEqual((self.state / "desktop-version").read_text(), "4\n")

    def test_runs_once(self):
        self.run_script()
        self.write("plasma-org.kde.plasma.desktop-appletsrc", "[Containments][1]\n")
        self.write("kdeglobals", KDEGLOBALS)
        self.run_script()
        self.assertTrue((self.config / "plasma-org.kde.plasma.desktop-appletsrc").exists())
        self.assertEqual((self.config / "kdeglobals").read_text(), KDEGLOBALS)

    def test_older_or_broken_stamp_migrates(self):
        self.state.mkdir(parents=True)
        (self.state / "desktop-version").write_text("garbage")
        self.write("plasma-org.kde.plasma.desktop-appletsrc", "[Containments][1]\n")
        self.run_script()
        self.assertFalse((self.config / "plasma-org.kde.plasma.desktop-appletsrc").exists())
        self.assertEqual((self.state / "desktop-version").read_text(), "4\n")

    def test_version_1_user_gets_explorer_and_keeps_layout_and_look(self):
        self.state.mkdir(parents=True)
        (self.state / "desktop-version").write_text("1\n")
        applets = (
            "[Containments][2][Applets][5][Configuration][General]\n"
            "launchers=applications:org.kde.dolphin.desktop,applications:org.klevix.center.desktop\n"
        )
        shortcuts = (
            "[kwin]\nOverview=Meta+Tab,Meta+W,Toggle Overview\n\n"
            "[services][org.kde.dolphin.desktop]\n_launch=Meta+E\n\n"
            "[services][org.kde.spectacle.desktop]\nRecordRegion=Meta+Shift+R\n"
        )
        self.write("plasma-org.kde.plasma.desktop-appletsrc", applets)
        self.write("kglobalshortcutsrc", shortcuts)
        self.write("kdeglobals", KDEGLOBALS)

        self.run_script()

        self.assertEqual((self.state / "desktop-version").read_text(), "4\n")
        layout = (self.config / "plasma-org.kde.plasma.desktop-appletsrc").read_text()
        self.assertIn(
            "launchers=applications:org.klevix.explorer.desktop,applications:org.klevix.center.desktop",
            layout,
        )
        keys = (self.config / "kglobalshortcutsrc").read_text()
        self.assertNotIn("dolphin", keys)
        self.assertIn("Overview=Meta+Tab", keys)
        self.assertIn("[services][org.kde.spectacle.desktop]\nRecordRegion=Meta+Shift+R", keys)
        # The look the user chose stays; the originals are in backup-2.
        self.assertEqual((self.config / "kdeglobals").read_text(), KDEGLOBALS)
        self.assertEqual((self.state / "backup-2/kglobalshortcutsrc").read_text(), shortcuts)
        self.assertEqual(
            (self.state / "backup-2/plasma-org.kde.plasma.desktop-appletsrc").read_text(), applets
        )

    def test_version_2_user_gets_the_klevix_splash(self):
        self.state.mkdir(parents=True)
        (self.state / "desktop-version").write_text("2\n")
        splash = "[KSplash]\nEngine=KSplashQML\nTheme=org.kde.breeze.desktop\n\n[Other]\nKeep=1\n"
        self.write("ksplashrc", splash)
        (self.config / "kdedefaults").mkdir()
        (self.config / "kdedefaults/ksplashrc").write_text("[KSplash]\nTheme=org.kde.breeze.desktop\n")
        self.write("kdeglobals", KDEGLOBALS)

        self.run_script()

        self.assertEqual((self.state / "desktop-version").read_text(), "4\n")
        left = (self.config / "ksplashrc").read_text()
        self.assertNotIn("Engine", left)
        self.assertNotIn("breeze", left)
        self.assertIn("Keep=1", left)
        self.assertNotIn("breeze", (self.config / "kdedefaults/ksplashrc").read_text())
        self.assertEqual((self.state / "backup-3/ksplashrc").read_text(), splash)
        self.assertEqual((self.config / "kdeglobals").read_text(), KDEGLOBALS)

    def test_version_3_user_with_remote_desktop_signs_in_with_own_password(self):
        self.state.mkdir(parents=True)
        (self.state / "desktop-version").write_text("3\n")
        rdp = "[General]\nAutostart=true\nListenPort=3389\nUsers=luciano\n"
        self.write("krdpserverrc", rdp)
        # A stand-in flatpak that records how it was called.
        bin_dir = self.home / "bin"
        bin_dir.mkdir()
        record = self.home / "flatpak-args"
        (bin_dir / "flatpak").write_text(f'#!/bin/sh\necho "$@" >>"{record}"\n')
        (bin_dir / "flatpak").chmod(0o755)

        env = {"HOME": str(self.home), "PATH": f"{bin_dir}:{os.environ.get('PATH', '/usr/bin:/bin')}"}
        subprocess.run(["sh", "-c", '. "$0"', str(SCRIPT)], env=env, check=True, capture_output=True)

        self.assertEqual((self.state / "desktop-version").read_text(), "4\n")
        left = (self.config / "krdpserverrc").read_text()
        self.assertNotIn("Users=", left)
        self.assertIn("Autostart=true", left)
        self.assertEqual((self.state / "backup-4/krdpserverrc").read_text(), rdp)
        self.assertEqual(
            record.read_text(), "permission-set kde-authorized remote-desktop org.kde.krdpserver yes\n"
        )

    def test_remote_desktop_off_is_left_alone(self):
        self.state.mkdir(parents=True)
        (self.state / "desktop-version").write_text("3\n")
        rdp = "[General]\nAutostart=false\nUsers=luciano\n"
        self.write("krdpserverrc", rdp)
        self.run_script()
        self.assertEqual((self.config / "krdpserverrc").read_text(), rdp)

    def test_leaves_nothing_in_the_session_environment(self):
        env = self.run_script()
        self.assertFalse([k for k in env if k.startswith(("kdm_", "KLEVIX_DESKTOP"))])
        out = subprocess.run(
            ["sh", "-c", '. "$0"; command -v klevix_desktop_migrate || echo none', str(SCRIPT)],
            env={"HOME": str(self.home), "PATH": os.environ.get("PATH", "/usr/bin:/bin")},
            capture_output=True,
            text=True,
            check=True,
        )
        self.assertEqual(out.stdout.strip(), "none")


if __name__ == "__main__":
    unittest.main()
