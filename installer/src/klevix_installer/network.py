# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Network in the installer environment (NetworkManager runs there too)."""

from __future__ import annotations

import ipaddress
import shlex
import subprocess

from .model import Network
from .runner import Runner


def addresses() -> list[str]:
    """Current IPv4 addresses as "interface address/prefix"."""
    try:
        out = subprocess.run(["ip", "-4", "-o", "addr", "show", "scope", "global"],
                             capture_output=True, text=True, timeout=5).stdout  # fmt: skip
    except (OSError, subprocess.SubprocessError):
        return []
    result = []
    for line in out.splitlines():
        parts = line.split()
        if len(parts) >= 4:
            result.append(f"{parts[1]} {parts[3]}")
    return result


def scan_wifi() -> list[tuple[str, int, str]]:
    """Visible wifi networks: (SSID, signal 0-100, security), strongest first."""
    try:
        out = subprocess.run(
            ["nmcli", "-t", "-f", "SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "yes"],
            capture_output=True, text=True, timeout=20,
        ).stdout  # fmt: skip
    except (OSError, subprocess.SubprocessError):
        return []
    seen: dict[str, tuple[str, int, str]] = {}
    for line in out.splitlines():
        fields = line.replace("\\:", "\0").split(":")
        if len(fields) < 3 or not fields[0]:
            continue
        ssid = fields[0].replace("\0", ":")
        signal = int(fields[1] or 0)
        if ssid not in seen or seen[ssid][1] < signal:
            seen[ssid] = (ssid, signal, fields[2])
    return sorted(seen.values(), key=lambda n: -n[1])


def apply(network: Network, runner: Runner) -> None:
    """Bring the installer environment online as configured (DHCP needs nothing)."""
    if network.mode == "static":
        s = network.static
        family = "ipv4" if ipaddress.ip_interface(s.address).version == 4 else "ipv6"
        cmd = ["nmcli", "connection", "add", "type", "ethernet", "con-name", "klevix-install",
               "ifname", s.interface or "*", f"{family}.method", "manual", f"{family}.addresses", s.address]  # fmt: skip
        if s.gateway:
            cmd += [f"{family}.gateway", s.gateway]
        if s.dns:
            cmd += [f"{family}.dns", " ".join(s.dns)]
        runner.run(["nmcli", "connection", "delete", "klevix-install"], check=False)
        runner.run(cmd, check=False)
        runner.run(["nmcli", "connection", "up", "klevix-install"], check=False)
    if network.wifi is not None:
        cmd = ["nmcli", "device", "wifi", "connect", network.wifi.ssid]
        if network.wifi.password:
            cmd += ["password", network.wifi.password]
        # Not through runner.run: the command line holds the wifi password.
        runner.log(f"$ nmcli device wifi connect {shlex.quote(network.wifi.ssid)} password ***")
        if not runner.dry_run:
            try:
                subprocess.run(cmd, capture_output=True, timeout=60, check=False)
            except subprocess.TimeoutExpired:
                runner.log("connecting to the wifi network timed out")
