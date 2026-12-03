# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""klevix firewall: is the firewall on, and is SSH (local network, keys only) on.

The firewall (ufw) is on by default and lets SSH in only from the local
network; SSH accepts keys only. Turning SSH off stops and disables the
server; the firewall rule stays, so turning it on again is one switch.
"""

from __future__ import annotations

import os
import subprocess
from pathlib import Path

from .common import EXIT_OK, Failure, Output, capture

UFW_CONF = Path("/etc/ufw/ufw.conf")
SSH_UNITS = ("ssh.service", "ssh.socket")


def firewall_active(conf: Path = UFW_CONF) -> bool:
    try:
        for line in conf.read_text().splitlines():
            if line.strip().startswith("ENABLED="):
                return line.split("=", 1)[1].strip().strip('"').lower() == "yes"
    except OSError:
        pass
    return False


def ssh_enabled() -> bool:
    for unit in SSH_UNITS:
        state = capture(["systemctl", "is-enabled", unit]).strip()
        if state in ("enabled", "enabled-runtime", "alias"):
            return True
    return capture(["systemctl", "is-active", "ssh.service"]).strip() == "active"


def command(args, out: Output) -> int:
    if args.ssh:
        if os.geteuid() != 0:
            raise Failure("turning SSH on or off needs administrator rights (run it with sudo)")
        if args.ssh == "on":
            result = subprocess.run(
                ["systemctl", "enable", "--now", "ssh.service"], capture_output=True, text=True
            )
        else:
            subprocess.run(["systemctl", "disable", "--now", "ssh.socket"], capture_output=True)
            result = subprocess.run(
                ["systemctl", "disable", "--now", "ssh.service"], capture_output=True, text=True
            )
        if result.returncode != 0:
            raise Failure(f"could not turn SSH {args.ssh}: {result.stderr.strip()}")
    active, ssh = firewall_active(), ssh_enabled()
    text = (
        f"Firewall: {'on' if active else 'off'}. "
        f"SSH: {'on (local network, keys only)' if ssh else 'off'}."
    )
    out.event("firewall", text, active=active, ssh=ssh)
    return EXIT_OK
