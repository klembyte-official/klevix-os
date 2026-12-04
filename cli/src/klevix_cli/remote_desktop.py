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
import json
import os
import pwd
import re
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path

from .common import EXIT_OK, Failure, Output, capture
from .firewall import firewall_active
from .rdp_password import SAM

PORT = 3389
LAN = ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "fe80::/10", "fc00::/7")
UNIT = "app-org.kde.krdpserver.service"
# The portal knows KRdp by the app id in its systemd unit name (app-<id>.service).
APP_ID = "org.kde.krdpserver"
PERMISSION_TABLE = "kde-authorized"
PERMISSION_ID = "remote-desktop"
AUTOLOGIN = Path("/etc/sddm.conf.d/20-klevix-remote-desktop.conf")
# What Klevix opened in the firewall, readable without root (the firewall rules
# themselves are not): status uses it to spot remote desktop turned on
# elsewhere (KDE's settings page) with the firewall still closed for it.
STATE = Path("/etc/klevix/remote-desktop.json")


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


def _allow_without_asking(target: Target, allow: bool) -> None:
    """KDE's portal asks "allow remote control?" on this computer's screen
    unless the app is in its "kde-authorized" permission table (see
    xdg-desktop-portal-kde, remotedesktop.cpp). Nobody can answer that
    question over RDP, so KRdp gets in without it while remote desktop is on."""
    tool = shutil.which("flatpak")
    if not tool:
        if allow:
            raise Failure("flatpak is missing, so remote control can't be allowed without a prompt")
        return
    if allow:
        cmd = [tool, "permission-set", PERMISSION_TABLE, PERMISSION_ID, APP_ID, "yes"]
    else:
        cmd = [tool, "permission-remove", PERMISSION_TABLE, PERMISSION_ID, APP_ID]
    proc = _user(target, cmd)
    if allow and proc.returncode != 0:
        raise Failure(f"could not allow remote control without a prompt: {proc.stderr.strip()}")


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


def _certificate(target: Target) -> tuple[Path, Path]:
    """The TLS certificate KRdp needs (only KDE's settings module makes one
    otherwise): self-signed, ten years, made once, as the user."""
    folder = target.home / ".local/share/krdpserver"
    certificate, key = folder / "klevix.crt", folder / "klevix.key"
    if not shutil.which("openssl"):
        raise Failure("openssl is missing, so no certificate for remote desktop can be made")
    script = (
        'umask 077 && mkdir -p "$1" && { [ -s "$2" ] && [ -s "$3" ] || '
        'openssl req -nodes -new -x509 -newkey rsa:3072 -keyout "$3" -out "$2" -days 3650 '
        '-subj "/CN=$(hostname)" -batch; }'
    )
    proc = _user(target, ["sh", "-c", script, "sh", str(folder), str(certificate), str(key)])
    if proc.returncode != 0:
        raise Failure(f"could not make a certificate for remote desktop: {proc.stderr.strip()}")
    return certificate, key


def _read_state() -> dict | None:
    try:
        data = json.loads(STATE.read_text())
    except (OSError, ValueError):
        return None
    return data if isinstance(data, dict) else None


def _write_state(allowed: list[str], headless: bool, user: str) -> None:
    text = json.dumps({"allowed": allowed, "headless": headless, "user": user}) + "\n"
    if os.geteuid() == 0:
        STATE.parent.mkdir(parents=True, exist_ok=True)
        STATE.write_text(text)
        STATE.chmod(0o644)
        return
    _root(["mkdir", "-p", str(STATE.parent)])
    proc = subprocess.run(["sudo", "tee", str(STATE)], input=text, text=True, stdout=subprocess.DEVNULL)
    if proc.returncode != 0:
        raise Failure(f"could not write {STATE}")


# Log lines of the RDP server worth showing: sign-in, security negotiation and
# errors, not the per-frame noise.
LOG_KEEP = re.compile(
    r"password|user|\bsam\b|nla|ntlm|credssp|auth|certificate|listen|nego|tls|logon|error|fail|session", re.I
)
LOG_DROP = re.compile(r"nullptr|check file descriptor|transport_check_fds", re.I)


def log_lines(text: str, limit: int = 60) -> list[str]:
    """The interesting lines of `journalctl -o short-iso` output, newest last."""
    keep = []
    for line in text.splitlines():
        if LOG_KEEP.search(line) and not LOG_DROP.search(line):
            keep.append(line.strip())
    return keep[-limit:]


def _windows_ready(target: Target) -> bool:
    """Whether the Windows client can sign in (NLA): the hash of the user's
    password is known (written by the PAM hook at the next sign-in on this
    computer, see rdp_password.py)."""
    return _user(target, ["test", "-s", str(target.home / SAM)]).returncode == 0


def _log(target: Target, out: Output) -> int:
    """The RDP server's recent sign-in attempts and errors (since boot)."""
    proc = _user(
        target,
        ["journalctl", "--user", "-u", UNIT, "-b", "--no-pager", "-o", "short-iso", "-n", "2000"],
    )
    lines = log_lines(proc.stdout)
    if not lines:
        out.event("log", "No remote desktop connections or errors since this computer started.", lines=[])
        return EXIT_OK
    out.event("log", "\n".join(lines), lines=lines)
    return EXIT_OK


def command(args, out: Output) -> int:
    target = _target()

    if args.state == "status":
        active = _user(target, ["systemctl", "--user", "is-active", UNIT]).stdout.strip() == "active"
        rules = _root_capture(["ufw", "status"], interactive=False)
        state = _read_state()
        if rules:
            extra = [s for s in _rdp_sources(rules) if s not in LAN]
        else:
            extra = [str(a) for a in (state or {}).get("allowed", []) if isinstance(a, str)]
        out.event(
            "remote-desktop",
            f"Remote desktop is {'on' if active else 'off'}.",
            active=active,
            allowed=extra,
            headless=AUTOLOGIN.exists(),
            user=target.name,
            rules_known=bool(rules),
            # Set up by Klevix (firewall opened); false when turned on elsewhere.
            configured=state is not None,
            firewall=firewall_active(),
            # Windows' Remote Desktop client can sign in (see _windows_ready).
            windows_ready=_windows_ready(target),
        )
        for line in rules.splitlines():
            if f"{PORT}/tcp" in line:
                out.event("rule", "  " + " ".join(line.split()))
        return EXIT_OK

    if args.state == "log":
        return _log(target, out)

    if args.state == "off":
        _user(target, ["systemctl", "--user", "disable", "--now", UNIT])
        try:
            _config(target, "Autostart", "false")
            _allow_without_asking(target, False)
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
            if STATE.exists():
                _root(["rm", "-f", str(STATE)], check=False)
            if AUTOLOGIN.exists():
                _root(["rm", "-f", str(AUTOLOGIN)], check=False)
            _autostart_file(target).unlink(missing_ok=True)
            # The password hash for Windows sign-in goes too.
            _user(target, ["rm", "-f", str(target.home / SAM)])
        out.event("done", "Remote desktop is off, and the firewall closed for it.")
        return EXIT_OK

    allowed = _validate(args.allow)
    _config(target, "Autostart", "true")
    _config(target, "AutogenerateCertificates", "true")
    _config(target, "ListenPort", str(PORT))
    # Sign in with your own user name and password: the Klevix KRdp checks
    # them with PAM. No separate remote desktop accounts, so KRdp never opens
    # the keyring (which would ask for its password after an automatic sign-in).
    _config(target, "Users", "")
    # No "allow remote control?" question on this computer's screen: KDE's
    # portal lets KRdp in without asking (only KRdp, by its app id).
    _allow_without_asking(target, True)
    certificate, key = _certificate(target)
    _config(target, "Certificate", str(certificate))
    _config(target, "CertificateKey", str(key))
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

    _write_state(allowed, args.headless, target.name)
    # Restart, so a running server picks up the new settings.
    _user(target, ["systemctl", "--user", "enable", UNIT])
    _user(target, ["systemctl", "--user", "restart", UNIT])
    windows_ready = _windows_ready(target)
    out.event(
        "done",
        "Remote desktop is on, from your local network"
        + (" and " + ", ".join(allowed) if allowed else "")
        + f".\nConnect to this computer's address, port {PORT}, and sign in as '{target.name}' "
        "with your own password."
        + (
            ""
            if windows_ready
            else "\nFor Windows' Remote Desktop Connection: lock the screen and unlock it once "
            "(or sign out and in), so it can check your password."
        ),
        allowed=allowed,
        headless=args.headless,
        windows_ready=windows_ready,
    )
    return EXIT_OK
