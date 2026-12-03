# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Facts about the machine the installer runs on."""

from __future__ import annotations

import os
import socket
import subprocess
from dataclasses import dataclass, field
from pathlib import Path

from .storage import LSBLK_COLUMNS, Disk, parse_lsblk


@dataclass
class Machine:
    firmware: str  # "uefi" or "bios"
    ram_bytes: int
    disks: list[Disk]
    nvidia: bool = False
    interfaces: list[str] = field(default_factory=list)
    wifi_interfaces: list[str] = field(default_factory=list)
    secure_boot: bool = False

    @property
    def low_memory(self) -> bool:
        return self.ram_bytes <= 4 * 1024**3 + 256 * 1024**2


def read_disks() -> list[Disk]:
    out = subprocess.run(
        ["lsblk", "-J", "-b", "-o", LSBLK_COLUMNS], check=True, capture_output=True, text=True
    ).stdout
    return parse_lsblk(out)


def ram_bytes(meminfo: str | None = None) -> int:
    text = meminfo if meminfo is not None else Path("/proc/meminfo").read_text()
    for line in text.splitlines():
        if line.startswith("MemTotal:"):
            return int(line.split()[1]) * 1024
    return 0


def has_nvidia_gpu(pci_root: Path = Path("/sys/bus/pci/devices")) -> bool:
    if not pci_root.is_dir():
        return False
    for dev in pci_root.iterdir():
        try:
            vendor = (dev / "vendor").read_text().strip()
            pci_class = (dev / "class").read_text().strip()
        except OSError:
            continue
        if vendor == "0x10de" and pci_class.startswith("0x03"):
            return True
    return False


def network_interfaces(net_root: Path = Path("/sys/class/net")) -> tuple[list[str], list[str]]:
    wired, wireless = [], []
    if not net_root.is_dir():
        return wired, wireless
    for iface in sorted(net_root.iterdir()):
        if iface.name == "lo" or not (iface / "device").exists():
            continue
        (wireless if (iface / "wireless").exists() else wired).append(iface.name)
    return wired, wireless


def secure_boot_enabled() -> bool:
    try:
        out = subprocess.run(["mokutil", "--sb-state"], capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.SubprocessError):
        return False
    return "SecureBoot enabled" in out


def is_online(host: str = "deb.debian.org", port: int = 80, timeout: float = 3.0) -> bool:
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True
    except OSError:
        return False


def probe() -> Machine:
    wired, wireless = network_interfaces()
    return Machine(
        firmware="uefi" if os.path.isdir("/sys/firmware/efi") else "bios",
        ram_bytes=ram_bytes(),
        disks=read_disks(),
        nvidia=has_nvidia_gpu(),
        interfaces=wired + wireless,
        wifi_interfaces=wireless,
        secure_boot=secure_boot_enabled(),
    )


DEMO_LSBLK = """{"blockdevices": [
 {"name": "sr0", "path": "/dev/sr0", "type": "rom", "size": 600000000, "mountpoints": ["/run/live/medium"]},
 {"name": "nvme0n1", "path": "/dev/nvme0n1", "type": "disk", "size": 512110190592, "model": "Samsung SSD 980 PRO",
  "tran": "nvme", "rm": false, "ro": false, "rota": false, "mountpoints": [null], "children": [
   {"name": "nvme0n1p3", "path": "/dev/nvme0n1p3", "type": "part", "size": 400000000000, "fstype": "ntfs"}]},
 {"name": "sda", "path": "/dev/sda", "type": "disk", "size": 2000398934016, "model": "WDC WD20EZRZ",
  "tran": "sata", "rm": false, "ro": false, "rota": true, "mountpoints": [null]},
 {"name": "sdb", "path": "/dev/sdb", "type": "disk", "size": 16000000000, "model": "USB stick",
  "tran": "usb", "rm": true, "ro": false, "rota": false, "mountpoints": [null]}
]}"""


def demo_machine() -> Machine:
    """A made-up desktop for dry runs on machines without lsblk."""
    return Machine(
        firmware="uefi",
        ram_bytes=16 * 1024**3,
        disks=parse_lsblk(DEMO_LSBLK),
        nvidia=True,
        interfaces=["enp4s0", "wlp5s0"],
        wifi_interfaces=["wlp5s0"],
        secure_boot=True,
    )
