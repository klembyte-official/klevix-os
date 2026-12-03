# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""klevix remote-desktop: RDP with KDE's KRdp server, off by default.

The firewall allows RDP from the local network, plus only the internet
addresses given with --allow (for example your home address). With
--headless, the desktop session starts at boot and locks itself, so a VM
without a screen can be reached over RDP.
"""

from __future__ import annotations

import getpass
import ipaddress
import os
import re
import shutil
import subprocess
from pathlib import Path

from .common import EXIT_OK, Failure, Output, capture

PORT = 3389
LAN = ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "fe80::/10", "fc00::/7")
UNIT = "app-org.kde.krdpserver.service"
AUTOLOGIN = Path("/etc/sddm.conf.d/20-klevix-remote-desktop.conf")


def _autostart_file() -> Path:
    return Path.home() / ".config/autostart/klevix-lock-at-login.desktop"


def _sudo(cmd: list[str]) -> None:
    full = cmd if os.geteuid() == 0 else ["sudo", *cmd]
    if subprocess.run(full).returncode != 0:
        raise Failure(f"'{' '.join(cmd)}' failed")


def _config(key: str, value: str) -> None:
    tool = shutil.which("kwriteconfig6")
    if not tool:
        raise Failure("the desktop is not installed (kwriteconfig6 is missing)")
    subprocess.run([tool, "--file", "krdpserverrc", "--group", "General", "--key", key, value], check=True)


def _rule(source: str) -> list[str]:
    return ["from", source, "to", "any", "port", str(PORT), "proto", "tcp"]


def _rdp_rule_numbers(numbered_status: str) -> list[int]:
    """Numbers of the allow rules for the RDP port in `ufw status numbered` output."""
    numbers = []
    for line in numbered_status.splitlines():
        match = re.match(r"^\[\s*(\d+)\]\s+(\S+)(?:\s+\(v6\))?\s+ALLOW\b", line)
        if match and match.group(2) == f"{PORT}/tcp":
            numbers.append(int(match.group(1)))
    return numbers


def _validate(addresses: list[str]) -> list[str]:
    result = []
    for address in addresses:
        try:
            result.append(str(ipaddress.ip_network(address, strict=False)))
        except ValueError:
            raise Failure(f"'{address}' is not an IP address or range") from None
    return result


def command(args, out: Output) -> int:
    if os.geteuid() == 0:
        raise Failure("run this as your own user (it asks for your password when it needs to)")
    user = getpass.getuser()

    if args.state == "status":
        active = capture(["systemctl", "--user", "is-active", UNIT]).strip() == "active"
        rules = [
            line for line in capture(["sudo", "-n", "ufw", "status"]).splitlines() if f"{PORT}/tcp" in line
        ]
        out.event("remote-desktop", f"Remote desktop is {'on' if active else 'off'}.", active=active)
        for line in rules:
            out.event("rule", "  " + " ".join(line.split()))
        return EXIT_OK

    if args.state == "off":
        subprocess.run(["systemctl", "--user", "disable", "--now", UNIT], capture_output=True)
        try:
            _config("Autostart", "false")
            # Rule numbers shift after each delete: remove from the highest down.
            for number in sorted(
                _rdp_rule_numbers(capture(["sudo", "ufw", "status", "numbered"])), reverse=True
            ):
                _sudo(["ufw", "--force", "delete", str(number)])
            left = _rdp_rule_numbers(capture(["sudo", "ufw", "status", "numbered"]))
            if left:
                raise Failure(
                    f"{len(left)} firewall rule(s) for port {PORT} are still open; see 'sudo ufw status'"
                )
        finally:
            if AUTOLOGIN.exists():
                _sudo(["rm", "-f", str(AUTOLOGIN)])
            _autostart_file().unlink(missing_ok=True)
        out.event("done", "Remote desktop is off, and the firewall closed for it.")
        return EXIT_OK

    allowed = _validate(args.allow)
    _config("Autostart", "true")
    _config("AutogenerateCertificates", "true")
    _config("ListenPort", str(PORT))
    for source in (*LAN, *allowed):
        _sudo(["ufw", "allow", *_rule(source), "comment", "Remote desktop"])

    if args.headless:
        autologin_text = f"[Autologin]\nUser={user}\nSession=plasma\nRelogin=true\n"
        _sudo(["sh", "-c", f"printf '%s' '{autologin_text}' > {AUTOLOGIN}"])
        autostart = _autostart_file()
        autostart.parent.mkdir(parents=True, exist_ok=True)
        autostart.write_text(
            "[Desktop Entry]\nType=Application\nName=Lock the screen at login\n"
            "Exec=loginctl lock-session\nX-KDE-autostart-phase=2\nNoDisplay=true\n"
        )

    subprocess.run(["systemctl", "--user", "enable", "--now", UNIT], capture_output=True)
    out.event(
        "done",
        "Remote desktop is on, from your local network"
        + (" and " + ", ".join(allowed) if allowed else "")
        + f".\nOne more step: in System Settings > Remote Desktop, add the account that may sign in "
        "(your user name and a password for remote sign-in).\n"
        f"Then connect with Remote Desktop to this computer's address, port {PORT}.",
        allowed=allowed,
        headless=args.headless,
    )
    if shutil.which("systemsettings") and os.environ.get("WAYLAND_DISPLAY"):
        subprocess.Popen(
            ["systemsettings", "kcm_krdpserver"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
        )
    return EXIT_OK
