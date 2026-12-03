# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""klevix remote-desktop: RDP with KDE's KRdp server, off by default.

The firewall allows RDP from the local network, plus only the internet
addresses given with --allow (for example your home address). With
--headless, the desktop session starts at boot and locks itself, so a VM
without a screen can be reached over RDP.

Run it as yourself from a terminal (it uses sudo for the firewall), or as
root through pkexec from Klevix Settings: then the desktop part is done for
the user who asked (PKEXEC_UID).
"""

from __future__ import annotations

import ipaddress
import os
import pwd
import re
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path

from .common import EXIT_OK, Failure, Output, capture

PORT = 3389
LAN = ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "fe80::/10", "fc00::/7")
UNIT = "app-org.kde.krdpserver.service"
AUTOLOGIN = Path("/etc/sddm.conf.d/20-klevix-remote-desktop.conf")


@dataclass
class Target:
    """The desktop user the command acts for."""

    name: str
    uid: int
    gid: int
    home: Path


def _target() -> Target:
    if os.geteuid() != 0:
        entry = pwd.getpwuid(os.getuid())
    else:
        uid = os.environ.get("PKEXEC_UID") or os.environ.get("SUDO_UID")
        if not uid or not uid.isdigit() or int(uid) == 0:
            raise Failure("run this as your own user (it asks for your password when it needs to)")
        entry = pwd.getpwuid(int(uid))
    return Target(entry.pw_name, entry.pw_uid, entry.pw_gid, Path(entry.pw_dir))


def _root(cmd: list[str], check: bool = True) -> subprocess.CompletedProcess:
    """Run a command as root: directly under pkexec, through sudo otherwise."""
    full = cmd if os.geteuid() == 0 else ["sudo", *cmd]
    proc = subprocess.run(full, capture_output=True, text=True)
    if check and proc.returncode != 0:
        raise Failure(f"'{' '.join(cmd)}' failed: {proc.stderr.strip()}")
    return proc


def _root_capture(cmd: list[str], interactive: bool = True) -> str:
    if os.geteuid() == 0:
        return capture(cmd)
    return capture(["sudo", *([] if interactive else ["-n"]), *cmd])


def _user(target: Target, cmd: list[str], stdin: str | None = None) -> subprocess.CompletedProcess:
    """Run a command as the desktop user, in their session (systemd --user, D-Bus)."""
    if os.geteuid() != 0:
        return subprocess.run(cmd, capture_output=True, text=True, input=stdin)
    runtime = f"/run/user/{target.uid}"
    env = [
        f"HOME={target.home}",
        f"USER={target.name}",
        f"XDG_RUNTIME_DIR={runtime}",
        f"DBUS_SESSION_BUS_ADDRESS=unix:path={runtime}/bus",
    ]
    return subprocess.run(
        ["runuser", "-u", target.name, "--", "env", *env, *cmd], capture_output=True, text=True, input=stdin
    )


def _autostart_file(target: Target) -> Path:
    return target.home / ".config/autostart/klevix-lock-at-login.desktop"


def _config(target: Target, key: str, value: str) -> None:
    tool = shutil.which("kwriteconfig6")
    if not tool:
        raise Failure("the desktop is not installed (kwriteconfig6 is missing)")
    proc = _user(target, [tool, "--file", "krdpserverrc", "--group", "General", "--key", key, value])
    if proc.returncode != 0:
        raise Failure(f"could not change the remote desktop setting {key}")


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


def _rdp_sources(status: str) -> list[str]:
    """Allowed sources of the RDP rules in `ufw status` output ("Anywhere" left out)."""
    # "3389/tcp (v6)   ALLOW   fe80::/10   # Remote desktop"
    sources = []
    for line in status.splitlines():
        fields = line.split()
        if not fields or fields[0] != f"{PORT}/tcp" or "ALLOW" not in fields:
            continue
        position = fields.index("ALLOW") + 1
        if position < len(fields):
            source = fields[position]
            if source not in sources and not source.startswith("Anywhere"):
                sources.append(source)
    return sources


def _validate(addresses: list[str]) -> list[str]:
    result = []
    for address in addresses:
        try:
            result.append(str(ipaddress.ip_network(address, strict=False)))
        except ValueError:
            raise Failure(f"'{address}' is not an IP address or range") from None
    return result


def _write_owned(path: Path, text: str, target: Target) -> None:
    """Write a file in the user's home as the user (never as root: a link the
    user planted there must not lead root to write somewhere else)."""
    script = 'mkdir -p "$(dirname "$1")" && cat >"$1"'
    if _user(target, ["sh", "-c", script, "sh", str(path)], stdin=text).returncode != 0:
        raise Failure(f"could not write {path}")


def command(args, out: Output) -> int:
    target = _target()

    if args.state == "status":
        active = _user(target, ["systemctl", "--user", "is-active", UNIT]).stdout.strip() == "active"
        rules = _root_capture(["ufw", "status"], interactive=False)
        extra = [s for s in _rdp_sources(rules) if s not in LAN]
        out.event(
            "remote-desktop",
            f"Remote desktop is {'on' if active else 'off'}.",
            active=active,
            allowed=extra,
            headless=AUTOLOGIN.exists(),
            rules_known=bool(rules),
        )
        for line in rules.splitlines():
            if f"{PORT}/tcp" in line:
                out.event("rule", "  " + " ".join(line.split()))
        return EXIT_OK

    if args.state == "off":
        _user(target, ["systemctl", "--user", "disable", "--now", UNIT])
        try:
            _config(target, "Autostart", "false")
            # Rule numbers shift after each delete: remove from the highest down.
            for number in sorted(
                _rdp_rule_numbers(_root_capture(["ufw", "status", "numbered"])), reverse=True
            ):
                _root(["ufw", "--force", "delete", str(number)])
            left = _rdp_rule_numbers(_root_capture(["ufw", "status", "numbered"]))
            if left:
                raise Failure(
                    f"{len(left)} firewall rule(s) for port {PORT} are still open; see 'sudo ufw status'"
                )
        finally:
            if AUTOLOGIN.exists():
                _root(["rm", "-f", str(AUTOLOGIN)], check=False)
            _autostart_file(target).unlink(missing_ok=True)
        out.event("done", "Remote desktop is off, and the firewall closed for it.")
        return EXIT_OK

    allowed = _validate(args.allow)
    _config(target, "Autostart", "true")
    _config(target, "AutogenerateCertificates", "true")
    _config(target, "ListenPort", str(PORT))
    # Start from a clean set of rules, so removed addresses are closed again.
    for number in sorted(_rdp_rule_numbers(_root_capture(["ufw", "status", "numbered"])), reverse=True):
        _root(["ufw", "--force", "delete", str(number)])
    for source in (*LAN, *allowed):
        _root(["ufw", "allow", *_rule(source), "comment", "Remote desktop"])

    if args.headless:
        autologin_text = f"[Autologin]\nUser={target.name}\nSession=plasma\nRelogin=true\n"
        if os.geteuid() == 0:
            AUTOLOGIN.parent.mkdir(parents=True, exist_ok=True)
            AUTOLOGIN.write_text(autologin_text)
        else:
            proc = subprocess.run(["sudo", "tee", str(AUTOLOGIN)], input=autologin_text, text=True,
                                  stdout=subprocess.DEVNULL)  # fmt: skip
            if proc.returncode != 0:
                raise Failure("could not turn on the automatic sign-in for headless mode")
        _write_owned(
            _autostart_file(target),
            "[Desktop Entry]\nType=Application\nName=Lock the screen at login\n"
            "Exec=loginctl lock-session\nX-KDE-autostart-phase=2\nNoDisplay=true\n",
            target,
        )
    else:
        if AUTOLOGIN.exists():
            _root(["rm", "-f", str(AUTOLOGIN)], check=False)
        _autostart_file(target).unlink(missing_ok=True)

    _user(target, ["systemctl", "--user", "enable", "--now", UNIT])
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
    if os.geteuid() != 0 and shutil.which("systemsettings") and os.environ.get("WAYLAND_DISPLAY"):
        subprocess.Popen(
            ["systemsettings", "kcm_krdpserver"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
        )
    return EXIT_OK
