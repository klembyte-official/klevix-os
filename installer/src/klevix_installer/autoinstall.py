# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Find and load an autoinstall file.

Searched in this order:
  1. klevix.autoinstall=<path or http(s) URL> on the kernel command line
  2. /klevix-autoinstall.yaml on the installation medium
  3. klevix-autoinstall.yaml at the top of any other partition or disk
     (a USB stick, or a small virtual disk in CI)
"""

from __future__ import annotations

import json
import os
import subprocess
import urllib.request
from dataclasses import dataclass
from pathlib import Path

import yaml

from .model import ConfigError, InstallConfig, from_autoinstall

FILE_NAME = "klevix-autoinstall.yaml"
LIVE_MEDIUM = Path("/run/live/medium")
MOUNT_ROOT = Path("/run/klevix/autoinstall")


@dataclass
class Autoinstall:
    config: InstallConfig
    interactive: bool
    source: str
    directory: str | None  # where files next to the YAML can be found (late_commands)


def kernel_arg(cmdline: str, name: str) -> str | None:
    for token in cmdline.split():
        if token.startswith(name + "="):
            return token.split("=", 1)[1]
    return None


def parse(text: str, source: str) -> tuple[InstallConfig, bool]:
    try:
        data = yaml.safe_load(text)
    except yaml.YAMLError as exc:
        raise ConfigError(f"{source}: not valid YAML: {exc}") from None
    try:
        return from_autoinstall(data)
    except ConfigError as exc:
        raise ConfigError(f"{source}: {exc}") from None


def _load_file(path: Path) -> Autoinstall:
    cfg, interactive = parse(path.read_text(), str(path))
    return Autoinstall(cfg, interactive, str(path), str(path.parent))


def _candidate_devices() -> list[str]:
    try:
        out = subprocess.run(
            ["lsblk", "-J", "-o", "PATH,TYPE,FSTYPE,MOUNTPOINTS"], capture_output=True, text=True, check=False
        ).stdout
    except OSError:
        # No lsblk (a dry run on another system): there is nothing to search.
        return []
    devices = []

    def walk(nodes):
        for node in nodes or []:
            fstype = node.get("fstype") or ""
            mounted = [m for m in node.get("mountpoints") or [] if m]
            if fstype in ("vfat", "exfat", "ext4", "ext2", "iso9660") and not any(
                m.startswith(str(LIVE_MEDIUM)) for m in mounted
            ):
                devices.append(node["path"])
            walk(node.get("children"))

    try:
        walk(json.loads(out).get("blockdevices"))
    except json.JSONDecodeError:
        return []
    return devices


def discover(cmdline_path: Path = Path("/proc/cmdline")) -> Autoinstall | None:
    cmdline = cmdline_path.read_text() if cmdline_path.exists() else ""
    location = kernel_arg(cmdline, "klevix.autoinstall")
    if location:
        if location.startswith(("http://", "https://")):
            with urllib.request.urlopen(location, timeout=30) as resp:
                text = resp.read().decode()
            cfg, interactive = parse(text, location)
            return Autoinstall(cfg, interactive, location, None)
        return _load_file(Path(location))

    on_medium = LIVE_MEDIUM / FILE_NAME
    if on_medium.exists():
        return _load_file(on_medium)

    for index, device in enumerate(_candidate_devices()):
        mountpoint = MOUNT_ROOT / str(index)
        mountpoint.mkdir(parents=True, exist_ok=True)
        # Still mounted from an earlier search (the launcher looks once before
        # the graphical installer starts).
        if os.path.ismount(mountpoint) and (mountpoint / FILE_NAME).exists():
            found = _load_file(mountpoint / FILE_NAME)
            found.source = f"{device}:/{FILE_NAME}"
            return found
        if (
            subprocess.run(["mount", "-o", "ro", device, str(mountpoint)], capture_output=True).returncode
            != 0
        ):
            continue
        candidate = mountpoint / FILE_NAME
        if candidate.exists():
            found = _load_file(candidate)
            found.source = f"{device}:/{FILE_NAME}"
            return found  # stays mounted: late_commands may read files next to it
        subprocess.run(["umount", str(mountpoint)], capture_output=True)
    return None
