# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Dry runs of the whole install against fake machines."""

import shlex
import unittest

from klevix_installer import system_files
from klevix_installer.autoinstall import parse
from klevix_installer.engine import Installer
from klevix_installer.hardware import Machine
from klevix_installer.runner import Runner
from klevix_installer.storage import GiB, parse_lsblk

from . import fixtures
from .test_model import MINIMAL


def dry_install(fixture=fixtures.VM_EMPTY, firmware="uefi", ram=8 * GiB, nvidia=False, **changes):
    cfg, _ = parse(MINIMAL, "test")
    for path, value in changes.items():
        obj = cfg
        *parents, leaf = path.split("__")
        for name in parents:
            obj = getattr(obj, name)
        setattr(obj, leaf, value)
    machine = Machine(firmware=firmware, ram_bytes=ram, disks=parse_lsblk(fixture), nvidia=nvidia)
    log = []
    progress = []
    runner = Runner(log.append, dry_run=True)
    installer = Installer(cfg, machine, runner, lambda f, t: progress.append((f, t)), target="/target")
    installer.run()
    commands = [shlex.join(c) for c in runner.commands]
    return installer, commands, runner.files, progress, log


class DryRunTests(unittest.TestCase):
    def test_full_install_on_a_vm(self):
        _installer, cmds, files, progress, _ = dry_install()
        joined = "\n".join(cmds)
        self.assertIn("sgdisk --zap-all /dev/vda", joined)
        self.assertIn("cryptsetup luksFormat --type luks2", joined)
        self.assertIn("mkfs.btrfs -f -q -L klevix /dev/mapper/cryptroot", joined)
        self.assertIn("btrfs subvolume create /run/klevix/btrfs-top/@snapshots", joined)
        self.assertIn("unsquashfs -f -d /target -percentage", joined)
        self.assertIn("--uefi-secure-boot", joined)
        self.assertIn("chroot /target update-grub", joined)
        self.assertIn("/target/etc/crypttab", files)
        self.assertEqual(progress[-1], (1.0, "Klevix is installed"))
        fractions = [f for f, _ in progress]
        self.assertEqual(fractions, sorted(fractions), "progress never goes backwards")

    def test_secrets_never_reach_the_log(self):
        _, cmds, _, _, log = dry_install()
        text = "\n".join(log + cmds)
        self.assertNotIn("secret123", text)
        self.assertNotIn("correct horse battery", text)

    def test_unencrypted_install_has_no_luks(self):
        _, cmds, files, _, _ = dry_install(disk__encryption__enabled=False)
        self.assertFalse(any("cryptsetup luksFormat" in c for c in cmds))
        self.assertNotIn("/target/etc/crypttab", files)
        self.assertIn("mkfs.btrfs -f -q -L klevix /dev/vda4", cmds)

    def test_bios_machine_gets_grub_pc(self):
        _, cmds, _, _, _ = dry_install(firmware="bios")
        self.assertIn("chroot /target grub-install --target=i386-pc --recheck /dev/vda", cmds)
        self.assertFalse(any("x86_64-efi" in c for c in cmds))

    def test_small_machine_gets_a_swapfile(self):
        _, cmds, files, _, _ = dry_install(ram=4 * GiB - 300 * 1024**2)
        self.assertIn("btrfs filesystem mkswapfile --size 4096m /target/swap/swapfile", cmds)
        self.assertIn("/swap/swapfile none swap", files["/target/etc/fstab"])

    def test_offline_install_skips_downloads_with_a_note(self):
        installer, cmds, _, _, _ = dry_install(network__mode="offline")
        self.assertFalse(any("apt-get update" in c for c in cmds))
        self.assertTrue(any("No network" in n for n in installer.notes))

    def test_browser_and_bundle_when_online(self):
        _, cmds, _, _, _ = dry_install(options__browser="chromium", options__bundle="basic")
        install = [c for c in cmds if "apt-get install" in c and "chromium" in c]
        self.assertEqual(len(install), 1)
        self.assertIn("libreoffice-writer", install[0])

    def test_nvidia_is_installed_when_detected(self):
        _, cmds, _, _, _ = dry_install(nvidia=True)
        self.assertTrue(any("nvidia-driver" in c for c in cmds))
        _, cmds, _, _, _ = dry_install(nvidia=True, options__nvidia="no")
        self.assertFalse(any("nvidia-driver" in c for c in cmds))

    def test_lite_mode_flag(self):
        _, _, files, _, _ = dry_install(options__lite=True)
        self.assertIn("/target/etc/klevix/lite", files)

    def test_late_commands_run_last_before_finishing(self):
        _, cmds, _, _, _ = dry_install(late_commands=["echo hello > $TARGET/etc/motd"])
        late = cmds.index("sh -c 'echo hello > $TARGET/etc/motd'")
        grub = max(i for i, c in enumerate(cmds) if "update-grub" in c)
        self.assertGreater(late, grub)

    def test_klevix_apt_source_is_restored(self):
        _, cmds, _, _, _ = dry_install()
        self.assertTrue(
            any(
                c.endswith("/target/etc/apt/sources.list.d/klevix.sources") and c.startswith("mv ")
                for c in cmds
            )
        )


class SystemFileTests(unittest.TestCase):
    def setUp(self):
        self.installer, _, self.files, _, _ = dry_install()

    def test_fstab(self):
        fstab = self.files["/target/etc/fstab"]
        self.assertIn("/ btrfs noatime,compress=zstd:1,space_cache=v2,subvol=@ 0 0", fstab)
        self.assertIn("/.snapshots btrfs", fstab)
        self.assertIn("/boot/efi vfat umask=0077 0 1", fstab)

    def test_keyboard_defaults_to_us_international(self):
        self.assertIn('XKBLAYOUT="us"', self.files["/target/etc/default/keyboard"])
        self.assertIn('XKBVARIANT="intl"', self.files["/target/etc/default/keyboard"])

    def test_snapper_config(self):
        template = 'SUBVOLUME="/"\nTIMELINE_CREATE="yes"\nNUMBER_LIMIT="50"\n'
        out = system_files.snapper_root_config(template)
        self.assertIn('TIMELINE_CREATE="no"', out)
        self.assertIn('NUMBER_LIMIT="10"', out)
        self.assertIn('ALLOW_GROUPS="sudo"', out)

    def test_ufw_allows_ssh_from_lan_only(self):
        rules = [" ".join(c) for c in system_files.ufw_commands()]
        self.assertIn("ufw --force default deny incoming", rules)
        self.assertTrue(any("from 192.168.0.0/16" in r and "port 22" in r for r in rules))
        self.assertFalse(any("allow 22" in r or "from any" in r for r in rules))

    def test_static_network_keyfile(self):
        from klevix_installer.model import Network, StaticAddress, Wifi

        net = Network(
            mode="static",
            static=StaticAddress("enp1s0", "192.168.1.50/24", "192.168.1.1", ["1.1.1.1", "9.9.9.9"]),
            wifi=Wifi("Home", "hunter22"),
        )
        files = system_files.nm_connections(net)
        static = files["klevix-static.nmconnection"]
        self.assertIn("address1=192.168.1.50/24,192.168.1.1", static)
        self.assertIn("dns=1.1.1.1;9.9.9.9;", static)
        self.assertIn("interface-name=enp1s0", static)
        self.assertIn("psk=hunter22", files["klevix-wifi.nmconnection"])

    def test_authorized_keys_deduplicated(self):
        keys = ["ssh-ed25519 AAA a\n", "ssh-ed25519 AAA a\n# comment\nssh-rsa BBB b"]
        self.assertEqual(system_files.authorized_keys(keys), "ssh-ed25519 AAA a\nssh-rsa BBB b\n")


if __name__ == "__main__":
    unittest.main()
