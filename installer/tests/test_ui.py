# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Walk through every screen of the installer in a dry run."""

import asyncio
import os
import unittest
from pathlib import Path

from klevix_installer.hardware import demo_machine
from klevix_installer.log import InstallLog
from klevix_installer.ui import screens
from klevix_installer.ui.app import InstallerApp

SCREENSHOTS = os.environ.get("KLEVIX_SCREENSHOTS")  # directory for SVG screenshots, optional


class WalkThrough(unittest.TestCase):
    def test_full_interactive_install(self):
        asyncio.run(self.walk())

    async def type_into(self, pilot, selector, text):
        # Focus like Tab does (it scrolls the field into view); a click could
        # land on whatever covers the field.
        pilot.app.screen.query_one(selector).focus()
        await pilot.pause()
        await pilot.press(*text)

    async def press_continue(self, pilot):
        pilot.app.screen.query_one("#continue").press()
        await pilot.pause()

    async def shot(self, app, name):
        if SCREENSHOTS:
            Path(SCREENSHOTS).mkdir(parents=True, exist_ok=True)
            app.save_screenshot(filename=f"{name}.svg", path=SCREENSHOTS)

    async def walk(self):
        app = InstallerApp(log=InstallLog(None), dry_run=True, machine=demo_machine())
        async with app.run_test(size=(110, 36)) as pilot:
            await pilot.pause()
            self.assertIsInstance(app.screen, screens.LanguageScreen)
            await self.shot(app, "1-language")
            await self.press_continue(pilot)

            await pilot.pause(0.3)
            self.assertIsInstance(app.screen, screens.NetworkScreen)
            await self.shot(app, "2-network")
            await self.press_continue(pilot)
            for _ in range(20):
                await pilot.pause(0.1)
                if isinstance(app.screen, screens.DiskScreen):
                    break
            self.assertIsInstance(app.screen, screens.DiskScreen)
            self.assertTrue(app.online)

            # The first eligible disk is preselected; the USB stick is too small.
            self.assertEqual(app.screen.selected_disk().path, "/dev/nvme0n1")
            await self.press_continue(pilot)
            self.assertIn("Passphrase", str(app.screen.query_one("#error").render()))
            await self.type_into(pilot, "#pass1", "correct horse")
            await self.type_into(pilot, "#pass2", "correct horse")
            await self.shot(app, "3-disk")
            await self.press_continue(pilot)
            await pilot.pause()
            self.assertIsInstance(app.screen, screens.EraseConfirm)
            await self.shot(app, "3b-erase")
            pilot.app.screen.query_one("#yes").press()
            await pilot.pause()

            self.assertIsInstance(app.screen, screens.AccountScreen)
            await self.type_into(pilot, "#fullname", "Luciano Klemann")
            self.assertEqual(app.screen.query_one("#username").value, "luciano")
            await self.type_into(pilot, "#pw1", "secret123")
            await self.type_into(pilot, "#pw2", "secret123")
            await self.type_into(pilot, "#github", "Lucky13-Infiniti")
            await self.shot(app, "4-account")
            await self.press_continue(pilot)
            await pilot.pause()

            self.assertIsInstance(app.screen, screens.OptionsScreen)
            await self.shot(app, "5-options")
            await self.press_continue(pilot)
            await pilot.pause()

            self.assertIsInstance(app.screen, screens.SummaryScreen)
            await self.shot(app, "6-summary")
            cfg = app.cfg
            self.assertEqual(cfg.disk.device, "/dev/nvme0n1")
            self.assertEqual(cfg.account.username, "luciano")
            self.assertEqual(cfg.ssh.github_users, ["Lucky13-Infiniti"])
            self.assertEqual(cfg.options.nvidia, "yes")
            await self.press_continue(pilot)

            for _ in range(50):
                await pilot.pause(0.1)
                if app.screen.query_one("#continue").display:
                    break
            self.assertIsInstance(app.screen, screens.InstallScreen)
            self.assertIn("installed", str(app.screen.query_one("#stepname").render()))
            await self.shot(app, "7-installed")

            await pilot.press("f2")
            await pilot.pause()
            self.assertIsInstance(app.screen, screens.LogScreen)
            await self.shot(app, "8-log")


if __name__ == "__main__":
    unittest.main()
