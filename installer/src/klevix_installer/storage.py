# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Disks and partition layouts.

Everything here is pure: it turns `lsblk` output and the user's choice into a
StoragePlan. The engine carries the plan out. Layouts are strategies, so the
beta can add dual-boot next to Windows and manual partitioning without
touching the engine or the whole-disk layout.
"""

from __future__ import annotations

import json
from dataclasses import dataclass, field
from typing import Protocol

MiB = 1024 * 1024
GiB = 1024 * MiB

MIN_DISK_BYTES = 25 * 1000**3  # shown as "25 GB"
LIVE_MEDIUM = "/run/live/medium"

# GPT partition type codes (sgdisk short codes).
TYPE_BIOS_BOOT = "EF02"
TYPE_ESP = "EF00"
TYPE_LINUX = "8300"
TYPE_LINUX_ROOT_X86_64 = "8304"
TYPE_LINUX_LUKS = "8309"

BTRFS_OPTIONS = "noatime,compress=zstd:1,space_cache=v2"

# Subvolume layout. snapper snapshots "@" into "@snapshots"; /home, logs and
# caches stay out of root snapshots so a rollback never loses user files or logs.
SUBVOLUMES = (
    ("@", "/"),
    ("@home", "/home"),
    ("@snapshots", "/.snapshots"),
    ("@var_log", "/var/log"),
    ("@cache", "/var/cache"),
)


@dataclass
class Partition:
    path: str
    size: int
    fstype: str = ""
    label: str = ""
    parttype: str = ""
    mountpoints: list[str] = field(default_factory=list)


@dataclass
class Disk:
    path: str
    name: str
    size: int
    model: str = ""
    transport: str = ""
    removable: bool = False
    read_only: bool = False
    rotational: bool = False
    partitions: list[Partition] = field(default_factory=list)
    mountpoints: list[str] = field(default_factory=list)

    @property
    def is_live_medium(self) -> bool:
        points = list(self.mountpoints)
        for part in self.partitions:
            points += part.mountpoints
        return any(p and p.startswith(LIVE_MEDIUM) for p in points)

    @property
    def has_windows(self) -> bool:
        return any(p.fstype == "ntfs" for p in self.partitions)

    @property
    def description(self) -> str:
        model = self.model.strip() or "Disk"
        kind = "HDD" if self.rotational else ("NVMe" if self.transport == "nvme" else "SSD")
        return f"{model} ({kind}, {human_size(self.size)})"

    def ineligible_reason(self) -> str | None:
        if self.is_live_medium:
            return "this is the Klevix installation medium"
        if self.read_only:
            return "the disk is read-only"
        if self.size < MIN_DISK_BYTES:
            return f"too small: Klevix needs at least {human_size(MIN_DISK_BYTES)}"
        return None


def human_size(size: int) -> str:
    for unit, factor in (("TB", 1000**4), ("GB", 1000**3), ("MB", 1000**2)):
        if size >= factor:
            value = size / factor
            return f"{value:.0f} {unit}" if value >= 10 else f"{value:.1f} {unit}"
    return f"{size} B"


def partition_path(disk_path: str, number: int) -> str:
    """/dev/sda + 2 -> /dev/sda2; /dev/nvme0n1 + 2 -> /dev/nvme0n1p2."""
    return f"{disk_path}p{number}" if disk_path[-1].isdigit() else f"{disk_path}{number}"


LSBLK_COLUMNS = "NAME,PATH,TYPE,SIZE,MODEL,TRAN,RM,RO,ROTA,FSTYPE,LABEL,PARTTYPE,MOUNTPOINTS"


def parse_lsblk(output: str) -> list[Disk]:
    """Parse `lsblk -J -b -o LSBLK_COLUMNS` into installable-or-not disks."""
    disks = []
    for dev in json.loads(output).get("blockdevices", []):
        if dev.get("type") != "disk" or dev.get("name", "").startswith(("zram", "loop", "sr", "fd")):
            continue
        parts = []
        for child in dev.get("children") or []:
            if child.get("type") != "part":
                continue
            parts.append(
                Partition(
                    path=child.get("path") or f"/dev/{child['name']}",
                    size=int(child.get("size") or 0),
                    fstype=child.get("fstype") or "",
                    label=child.get("label") or "",
                    parttype=child.get("parttype") or "",
                    mountpoints=[m for m in child.get("mountpoints") or [] if m],
                )
            )
        disks.append(
            Disk(
                path=dev.get("path") or f"/dev/{dev['name']}",
                name=dev["name"],
                size=int(dev.get("size") or 0),
                model=dev.get("model") or "",
                transport=dev.get("tran") or "",
                removable=bool(dev.get("rm")),
                read_only=bool(dev.get("ro")),
                rotational=bool(dev.get("rota")),
                partitions=parts,
                mountpoints=[m for m in dev.get("mountpoints") or [] if m],
            )
        )
    return disks


def eligible_disks(disks: list[Disk]) -> list[Disk]:
    return [d for d in disks if d.ineligible_reason() is None]


def resolve_device(disks: list[Disk], device: str) -> Disk:
    """Find the target disk; "largest" picks the biggest installable disk."""
    candidates = eligible_disks(disks)
    if device == "largest":
        if not candidates:
            raise LookupError("no disk large enough to install Klevix")
        return max(candidates, key=lambda d: d.size)
    for disk in disks:
        if device in (disk.path, disk.name):
            reason = disk.ineligible_reason()
            if reason:
                raise LookupError(f"{disk.path} cannot be used: {reason}")
            return disk
    raise LookupError(f"disk {device} not found")


# --- Plans -----------------------------------------------------------------------------


@dataclass
class PartitionSpec:
    number: int
    role: str  # "bios_boot", "esp", "boot", "root"
    label: str
    type_code: str
    size_mib: int | None  # None: the rest of the disk


@dataclass
class StoragePlan:
    disk: str
    partitions: list[PartitionSpec]
    encrypted: bool
    luks_name: str = "cryptroot"
    subvolumes: tuple[tuple[str, str], ...] = SUBVOLUMES
    swapfile_mib: int = 0

    def path_of(self, role: str) -> str:
        for spec in self.partitions:
            if spec.role == role:
                return partition_path(self.disk, spec.number)
        raise KeyError(role)

    @property
    def root_device(self) -> str:
        """The block device that holds Btrfs: the opened LUKS volume or the partition."""
        return f"/dev/mapper/{self.luks_name}" if self.encrypted else self.path_of("root")

    @property
    def all_subvolumes(self) -> list[tuple[str, str]]:
        subvols = list(self.subvolumes)
        if self.swapfile_mib:
            subvols.append(("@swap", "/swap"))
        return subvols

    def sgdisk_args(self) -> list[str]:
        args = []
        for p in self.partitions:
            end = f"+{p.size_mib}M" if p.size_mib else "0"
            args += [f"-n{p.number}:0:{end}", f"-t{p.number}:{p.type_code}", f"-c{p.number}:{p.label}"]
        return args


def swapfile_size_mib(ram_bytes: int) -> int:
    """A swapfile only on machines with 4 GB or less; zram covers the rest."""
    if ram_bytes > 4 * GiB + 256 * MiB:  # firmware reserves a little of "4 GB"
        return 0
    return 4096


class Layout(Protocol):
    name: str
    label: str
    available: bool

    def plan(self, disk: Disk, encrypted: bool, ram_bytes: int) -> StoragePlan: ...


class WholeDiskLayout:
    """Erase the disk: BIOS boot, ESP, /boot, and Btrfs (optionally in LUKS2).

    The BIOS boot partition costs 1 MiB and makes the same disk boot on
    legacy BIOS machines too. /boot stays outside LUKS so GRUB never has to
    unlock the disk (one passphrase prompt, in the initramfs, and a faster boot).
    """

    name = "whole-disk"
    label = "Erase the disk and install Klevix"
    available = True

    def plan(self, disk: Disk, encrypted: bool, ram_bytes: int) -> StoragePlan:
        reason = disk.ineligible_reason()
        if reason:
            raise ValueError(f"{disk.path} cannot be used: {reason}")
        root_type = TYPE_LINUX_LUKS if encrypted else TYPE_LINUX_ROOT_X86_64
        return StoragePlan(
            disk=disk.path,
            partitions=[
                PartitionSpec(1, "bios_boot", "BIOS boot", TYPE_BIOS_BOOT, 1),
                PartitionSpec(2, "esp", "EFI system", TYPE_ESP, 512),
                PartitionSpec(3, "boot", "Klevix boot", TYPE_LINUX, 1024),
                PartitionSpec(4, "root", "Klevix", root_type, None),
            ],
            encrypted=encrypted,
            swapfile_mib=swapfile_size_mib(ram_bytes),
        )


class DualBootLayout:
    """Shrink Windows and install next to it. Arrives in the beta."""

    name = "dual-boot"
    label = "Install next to Windows"
    available = False

    def plan(self, disk: Disk, encrypted: bool, ram_bytes: int) -> StoragePlan:
        raise NotImplementedError("installing next to Windows arrives in the beta")


class ManualLayout:
    """Full manual partitioning behind "Advanced". Arrives in the beta."""

    name = "manual"
    label = "Advanced: partition manually"
    available = False

    def plan(self, disk: Disk, encrypted: bool, ram_bytes: int) -> StoragePlan:
        raise NotImplementedError("manual partitioning arrives in the beta")


LAYOUTS: dict[str, Layout] = {
    layout.name: layout for layout in (WholeDiskLayout(), DualBootLayout(), ManualLayout())
}


def make_plan(disks: list[Disk], device: str, strategy: str, encrypted: bool, ram_bytes: int) -> StoragePlan:
    layout = LAYOUTS.get(strategy)
    if layout is None:
        raise ValueError(f"unknown disk layout '{strategy}'")
    return layout.plan(resolve_device(disks, device), encrypted, ram_bytes)
