# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Btrfs snapshots of the system (snapper) and rolling back to one.

Layout (made by the installer): the top level of the Btrfs volume holds the
subvolumes @ (mounted at /), @home, @snapshots (mounted at /.snapshots),
@var_log and @cache. snapper keeps snapshot N of @ at @snapshots/N/snapshot.

A rollback makes a writable copy of the chosen snapshot, renames the current
@ to @rollback-<time> (kept, so the rollback itself can be undone) and puts
the copy in its place as @. The next boot uses it. /home, logs and caches are
not touched.
"""

from __future__ import annotations

import json
import os
import re
import time
from dataclasses import dataclass
from pathlib import Path

from .common import Failure, capture, run

TOP = Path("/run/klevix/btrfs-top")


@dataclass
class Snapshot:
    number: int
    kind: str  # single, pre, post
    date: str
    description: str
    important: bool


def available() -> bool:
    return Path("/etc/snapper/configs/root").exists()


def create(description: str, kind: str = "single", pre_number: int | None = None) -> int:
    cmd = ["snapper", "--no-dbus", "-c", "root", "create", "--print-number", "--cleanup-algorithm", "number",
           "--userdata", "important=yes", "--description", description, "--type", kind]  # fmt: skip
    if pre_number is not None:
        cmd += ["--pre-number", str(pre_number)]
    out = capture(cmd, check=True).strip()
    if not out.isdigit():
        raise Failure(f"snapper did not report a snapshot number ({out!r})")
    refresh_boot_menu()
    return int(out)


def refresh_boot_menu() -> None:
    """Add new snapshots to the "Klevix snapshots" boot menu (grub-btrfs)."""
    script = Path("/etc/grub.d/41_snapshots-btrfs")
    if script.exists() and Path("/boot/grub/grub.cfg").exists():
        capture([str(script)])


def parse_list(output: str) -> list[Snapshot]:
    data = json.loads(output or "{}")
    snaps = []
    for item in data.get("root", []):
        if item.get("number", 0) == 0:
            continue
        userdata = item.get("userdata") or {}
        snaps.append(
            Snapshot(
                number=int(item["number"]),
                kind=item.get("type", ""),
                date=item.get("date", ""),
                description=item.get("description", ""),
                important=userdata.get("important") == "yes",
            )
        )
    return snaps


def list_snapshots() -> list[Snapshot]:
    # Root reads the snapshots directly; other members of the sudo group go
    # through snapperd (D-Bus activated), which checks ALLOW_GROUPS.
    cmd = ["snapper", "--jsonout", "-c", "root", "list"]
    if os.geteuid() == 0:
        cmd.insert(1, "--no-dbus")
    return parse_list(capture(cmd, check=True))


def root_device() -> str:
    """The block device that holds the root Btrfs file system."""
    # Booted from a snapshot, / is an overlay (the snapshot plus a RAM layer);
    # /home is always mounted from the same Btrfs file system.
    for mountpoint in ("/", "/home", "/.snapshots"):
        out = capture(["findmnt", "-n", "-o", "SOURCE,FSTYPE", mountpoint]).strip()
        source, _, fstype = out.rpartition(" ")
        if fstype.strip() == "btrfs" and source:
            return re.sub(r"\[.*\]$", "", source.strip())
    raise Failure("cannot find the Btrfs file system of this installation")


def kernels_in_boot(boot: Path = Path("/boot")) -> list[str]:
    return sorted(p.name.removeprefix("vmlinuz-") for p in boot.glob("vmlinuz-*"))


def missing_kernel_modules(snapshot_root: Path, boot: Path = Path("/boot")) -> list[str]:
    """Kernels in /boot whose modules the snapshot lacks (/boot is shared, not snapshotted)."""
    return [k for k in kernels_in_boot(boot) if not (snapshot_root / "usr/lib/modules" / k).is_dir()]


def cached_kernel_package(version: str, cache: Path = Path("/var/cache/apt/archives")) -> Path | None:
    matches = sorted(cache.glob(f"linux-image-{version}_*.deb"))
    return matches[-1] if matches else None


def rollback(number: int, dry_run: bool = False) -> str:
    """Make snapshot `number` the system on the next boot. Returns the name the old @ was kept under."""
    device = root_device()
    if not device:
        raise Failure("cannot find the root file system")
    TOP.mkdir(parents=True, exist_ok=True)
    run(["mount", "-o", "subvolid=5", device, str(TOP)])
    try:
        source = TOP / "@snapshots" / str(number) / "snapshot"
        if not source.is_dir():
            raise Failure(f"snapshot {number} does not exist")
        kept = f"@rollback-{time.strftime('%Y%m%d-%H%M%S')}"
        new = TOP / "@new"
        if new.exists():
            run(["btrfs", "subvolume", "delete", str(new)], quiet=True)
        if dry_run:
            return kept
        run(["btrfs", "subvolume", "snapshot", str(source), str(new)], quiet=True)

        # /boot is not part of snapshots. If an update installed a newer kernel
        # since this snapshot, put that kernel's modules into the copy, from
        # apt's package cache (which lives outside the snapshots).
        for version in missing_kernel_modules(new):
            deb = cached_kernel_package(version)
            if deb is None:
                run(["btrfs", "subvolume", "delete", str(new)], quiet=True)
                raise Failure(
                    f"snapshot {number} is older than kernel {version} and its package is no longer cached; "
                    "choose a newer snapshot"
                )
            run(["dpkg", "--root", str(new), "--unpack", "--force-depends", str(deb)], quiet=True)

        (TOP / "@").rename(TOP / kept)
        new.rename(TOP / "@")
        return kept
    finally:
        run(["umount", str(TOP)], quiet=True, check=False)
