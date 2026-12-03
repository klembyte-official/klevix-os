# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Fake `lsblk -J -b` outputs for the disk tests."""

import json

GiB = 1024**3


def part(path, size, fstype="", mountpoints=None, parttype=""):
    return {
        "name": path.rsplit("/", 1)[1],
        "path": path,
        "type": "part",
        "size": size,
        "fstype": fstype,
        "parttype": parttype,
        "mountpoints": mountpoints or [None],
    }


def disk(path, size, model="", tran="", rota=False, rm=False, ro=False, children=None, mountpoints=None):
    return {
        "name": path.rsplit("/", 1)[1],
        "path": path,
        "type": "disk",
        "size": size,
        "model": model,
        "tran": tran,
        "rm": rm,
        "ro": ro,
        "rota": rota,
        "fstype": None,
        "mountpoints": mountpoints or [None],
        "children": children or [],
    }


def lsblk(*devices):
    return json.dumps({"blockdevices": list(devices)})


# A VM: the ISO on a CD drive, one empty virtio disk.
VM_EMPTY = lsblk(
    {
        "name": "sr0",
        "path": "/dev/sr0",
        "type": "rom",
        "size": 600 * 1024**2,
        "mountpoints": ["/run/live/medium"],
    },
    disk("/dev/vda", 40 * GiB, tran=""),
)

# A desktop booted from a USB stick: an NVMe disk with Windows, a SATA HDD.
DESKTOP_WINDOWS = lsblk(
    disk(
        "/dev/sda",
        16 * GiB,
        model="SanDisk Ultra",
        tran="usb",
        rm=True,
        children=[part("/dev/sda1", 16 * GiB, "iso9660", ["/run/live/medium"])],
    ),
    disk(
        "/dev/nvme0n1",
        512 * GiB,
        model="Samsung SSD 980 PRO",
        tran="nvme",
        children=[
            part("/dev/nvme0n1p1", 100 * 1024**2, "vfat"),
            part("/dev/nvme0n1p2", 16 * 1024**2),
            part("/dev/nvme0n1p3", 400 * GiB, "ntfs"),
            part("/dev/nvme0n1p4", 600 * 1024**2, "ntfs"),
        ],
    ),
    disk("/dev/sdb", 2000 * GiB, model="WDC WD20EZRZ", tran="sata", rota=True),
    {"name": "zram0", "path": "/dev/zram0", "type": "disk", "size": 2 * GiB},
)

# Too small to install to.
TINY = lsblk(disk("/dev/vda", 16 * GiB))

# An eMMC laptop-style device name.
EMMC = lsblk(disk("/dev/mmcblk0", 64 * GiB, model="eMMC"))
