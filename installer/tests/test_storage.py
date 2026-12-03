# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte

import unittest

from klevix_installer import storage
from klevix_installer.storage import GiB, make_plan, parse_lsblk, partition_path, resolve_device

from . import fixtures


class ParseTests(unittest.TestCase):
    def test_cdrom_and_zram_are_not_disks(self):
        names = [d.name for d in parse_lsblk(fixtures.VM_EMPTY)]
        self.assertEqual(names, ["vda"])
        names = [d.name for d in parse_lsblk(fixtures.DESKTOP_WINDOWS)]
        self.assertNotIn("zram0", names)

    def test_live_usb_stick_is_never_eligible(self):
        disks = {d.name: d for d in parse_lsblk(fixtures.DESKTOP_WINDOWS)}
        self.assertTrue(disks["sda"].is_live_medium)
        self.assertIn("installation medium", disks["sda"].ineligible_reason())
        self.assertEqual([d.name for d in storage.eligible_disks(disks.values())], ["nvme0n1", "sdb"])

    def test_windows_is_detected_for_the_dual_boot_screen(self):
        disks = {d.name: d for d in parse_lsblk(fixtures.DESKTOP_WINDOWS)}
        self.assertTrue(disks["nvme0n1"].has_windows)
        self.assertFalse(disks["sdb"].has_windows)

    def test_small_disk_is_rejected_with_a_reason(self):
        (disk,) = parse_lsblk(fixtures.TINY)
        self.assertIn("too small", disk.ineligible_reason())
        with self.assertRaises(LookupError):
            resolve_device([disk], "largest")

    def test_description(self):
        disks = {d.name: d for d in parse_lsblk(fixtures.DESKTOP_WINDOWS)}
        self.assertEqual(disks["nvme0n1"].description, "Samsung SSD 980 PRO (NVMe, 550 GB)")
        self.assertEqual(disks["sdb"].description, "WDC WD20EZRZ (HDD, 2.1 TB)")


class DeviceTests(unittest.TestCase):
    def test_partition_names(self):
        self.assertEqual(partition_path("/dev/sda", 2), "/dev/sda2")
        self.assertEqual(partition_path("/dev/vda", 4), "/dev/vda4")
        self.assertEqual(partition_path("/dev/nvme0n1", 2), "/dev/nvme0n1p2")
        self.assertEqual(partition_path("/dev/mmcblk0", 1), "/dev/mmcblk0p1")

    def test_largest_skips_the_live_stick(self):
        disks = parse_lsblk(fixtures.DESKTOP_WINDOWS)
        self.assertEqual(resolve_device(disks, "largest").path, "/dev/sdb")

    def test_by_name_or_path(self):
        disks = parse_lsblk(fixtures.DESKTOP_WINDOWS)
        self.assertEqual(resolve_device(disks, "nvme0n1").path, "/dev/nvme0n1")
        self.assertEqual(resolve_device(disks, "/dev/nvme0n1").path, "/dev/nvme0n1")

    def test_refuses_the_live_medium_and_unknown_disks(self):
        disks = parse_lsblk(fixtures.DESKTOP_WINDOWS)
        with self.assertRaisesRegex(LookupError, "installation medium"):
            resolve_device(disks, "/dev/sda")
        with self.assertRaisesRegex(LookupError, "not found"):
            resolve_device(disks, "/dev/sdz")


class WholeDiskPlanTests(unittest.TestCase):
    def plan(self, fixture=fixtures.VM_EMPTY, device="largest", encrypted=True, ram=8 * GiB):
        return make_plan(parse_lsblk(fixture), device, "whole-disk", encrypted, ram)

    def test_layout_on_a_vm(self):
        plan = self.plan()
        self.assertEqual([p.role for p in plan.partitions], ["bios_boot", "esp", "boot", "root"])
        self.assertEqual(plan.path_of("esp"), "/dev/vda2")
        self.assertEqual(plan.path_of("root"), "/dev/vda4")
        self.assertEqual(plan.root_device, "/dev/mapper/cryptroot")
        self.assertEqual(
            plan.sgdisk_args(),
            [
                "-n1:0:+1M", "-t1:EF02", "-c1:BIOS boot",
                "-n2:0:+512M", "-t2:EF00", "-c2:EFI system",
                "-n3:0:+1024M", "-t3:8300", "-c3:Klevix boot",
                "-n4:0:0", "-t4:8309", "-c4:Klevix",
            ],
        )  # fmt: skip

    def test_unencrypted_root_uses_the_partition_and_root_type(self):
        plan = self.plan(encrypted=False)
        self.assertEqual(plan.root_device, "/dev/vda4")
        self.assertEqual(plan.partitions[-1].type_code, storage.TYPE_LINUX_ROOT_X86_64)

    def test_nvme_partition_paths(self):
        plan = self.plan(fixtures.DESKTOP_WINDOWS, "/dev/nvme0n1")
        self.assertEqual(plan.path_of("root"), "/dev/nvme0n1p4")

    def test_subvolumes(self):
        names = [s for s, _ in self.plan().all_subvolumes]
        self.assertEqual(names, ["@", "@home", "@snapshots", "@var_log", "@cache"])

    def test_swapfile_only_on_small_machines(self):
        self.assertEqual(self.plan(ram=8 * GiB).swapfile_mib, 0)
        small = self.plan(ram=4 * GiB - 300 * 1024**2)
        self.assertEqual(small.swapfile_mib, 4096)
        self.assertIn(("@swap", "/swap"), small.all_subvolumes)

    def test_dual_boot_and_manual_are_reserved_for_the_beta(self):
        disks = parse_lsblk(fixtures.DESKTOP_WINDOWS)
        for strategy in ("dual-boot", "manual"):
            self.assertFalse(storage.LAYOUTS[strategy].available)
            with self.assertRaisesRegex(NotImplementedError, "beta"):
                make_plan(disks, "/dev/nvme0n1", strategy, True, 8 * GiB)

    def test_unknown_layout(self):
        with self.assertRaises(ValueError):
            make_plan(parse_lsblk(fixtures.VM_EMPTY), "largest", "raid", True, 8 * GiB)


if __name__ == "__main__":
    unittest.main()
