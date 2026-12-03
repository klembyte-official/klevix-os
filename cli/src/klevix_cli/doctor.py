# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""klevix doctor: a few lines about the system, easy to paste into a bug report.

No user names, host names or addresses: the report is meant to be shared.
"""

from __future__ import annotations

import os
import platform
import re
import shutil
from pathlib import Path

from . import snapshots
from .common import Failure, capture, os_release, version_string


def gpus() -> list[str]:
    """GPU names with their kernel driver, from lspci -k."""
    out = capture(["lspci", "-k"])
    result, current = [], None
    for line in out.splitlines():
        if re.search(r"(VGA compatible controller|3D controller|Display controller)", line):
            current = line.split(": ", 1)[-1].strip()
            result.append(current)
        elif current and line.strip().startswith("Kernel driver in use:"):
            result[-1] = f"{current} [{line.split(':', 1)[1].strip()}]"
            current = None
    return result or ["unknown"]


def memory() -> tuple[int, int]:
    values = {}
    for line in Path("/proc/meminfo").read_text().splitlines():
        key, rest = line.split(":", 1)
        values[key] = int(rest.split()[0]) // 1024
    return values.get("MemTotal", 0), values.get("MemTotal", 0) - values.get("MemAvailable", 0)


def secure_boot() -> str:
    out = capture(["mokutil", "--sb-state"]).strip()
    if "enabled" in out:
        return "on"
    if "disabled" in out:
        return "off"
    return "off (BIOS boot)" if not os.path.isdir("/sys/firmware/efi") else "unknown"


def failed_units() -> list[str]:
    out = capture(["systemctl", "--failed", "--no-legend", "--plain"])
    return [line.split()[0] for line in out.splitlines() if line.strip()]


def collect() -> dict:
    total, used = memory()
    disk = shutil.disk_usage("/")
    cpu = "unknown"
    for line in Path("/proc/cpuinfo").read_text().splitlines():
        if line.startswith("model name"):
            cpu = line.split(":", 1)[1].strip()
            break
    try:
        snaps = len(snapshots.list_snapshots()) if snapshots.available() else 0
    except Failure:
        snaps = 0
    return {
        "version": version_string(os_release()),
        "kernel": platform.release(),
        "cpu": f"{cpu} ({os.cpu_count()} threads)",
        "gpu": gpus(),
        "ram_mb": {"total": total, "used": used},
        "disk_gb": {"total": round(disk.total / 1e9), "free": round(disk.free / 1e9)},
        "secure_boot": secure_boot(),
        "firmware": "UEFI" if os.path.isdir("/sys/firmware/efi") else "BIOS",
        "session": os.environ.get("XDG_SESSION_TYPE", "none"),
        "lite_mode": os.path.exists("/etc/klevix/lite"),
        "snapshots": snaps,
        "failed_units": failed_units(),
    }


def render(r: dict) -> str:
    return "\n".join(
        [
            f"Klevix:       {r['version']}",
            f"Kernel:       {r['kernel']}",
            f"CPU:          {r['cpu']}",
            f"GPU:          {'; '.join(r['gpu'])}",
            f"RAM:          {r['ram_mb']['used']} MB used of {r['ram_mb']['total']} MB",
            f"Disk (/):     {r['disk_gb']['free']} GB free of {r['disk_gb']['total']} GB",
            f"Boot:         {r['firmware']}, Secure Boot {r['secure_boot']}",
            f"Session:      {r['session']}{', lite mode' if r['lite_mode'] else ''}",
            f"Snapshots:    {r['snapshots']}",
            f"Failed units: {', '.join(r['failed_units']) or 'none'}",
        ]
    )
