# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""klevix privacy: telemetry and crash reports, both off unless you opt in.

Telemetry sends at most one small report a day: the Klevix version, a
hardware summary, boot time, memory in use, language and lite mode, under a
random ID made when you opt in and deleted when you opt out. Crash reports
say which Klevix desktop component crashed and where, with home paths, user
names, IP addresses and host names removed. Nothing is sent while both are
off (docs/website/api.md: POST /telemetry, POST /crash-reports).
"""

from __future__ import annotations

import ipaddress
import json
import os
import re
import signal
import socket
import urllib.error
import urllib.request
import uuid
from datetime import UTC, date, datetime
from pathlib import Path

from .common import EXIT_OK, Failure, Output, capture, version_string

CONFIG = Path("/etc/klevix/privacy.conf")
STATE = Path("/var/lib/klevix")
INSTALL_ID = STATE / "install-id"
TELEMETRY_SENT = STATE / "telemetry-sent"
CRASHES_SENT = STATE / "crashes-sent"
API = os.environ.get("KLEVIX_API_URL", "https://klevix.klembyte.com/api/v1")

# Programs whose crashes are reported (only with crash reports on).
COMPONENTS = {
    "klevix-center": "klevix-center",
    "klevix-settings": "klevix-settings",
    "klevix-welcome": "klevix-welcome",
    "plasmashell": "plasmashell",
    "kwin_wayland": "kwin",
    "krunner": "krunner",
    "dolphin": "dolphin",
}


def read_config(path: Path = CONFIG) -> dict[str, bool]:
    values = {"telemetry": False, "crash_reports": False}
    try:
        for line in path.read_text().splitlines():
            key, _, value = line.partition("=")
            key = key.strip().replace("-", "_")
            if key in values:
                values[key] = value.strip().lower() in ("on", "yes", "true", "1")
    except OSError:
        pass
    return values


def write_config(values: dict[str, bool], path: Path = CONFIG) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = "".join(f"{k.replace('_', '-')}={'on' if v else 'off'}\n" for k, v in values.items())
    path.write_text("# Klevix privacy choices (klevix privacy). Both off by default.\n" + text)


def command(args, out: Output) -> int:
    if getattr(args, "send", False):
        if os.geteuid() != 0:
            raise Failure("sending runs from the klevix-telemetry timer, as root")
        return send_scheduled(out)
    changes = {}
    if args.telemetry:
        changes["telemetry"] = args.telemetry == "on"
    if args.crash_reports:
        changes["crash_reports"] = args.crash_reports == "on"
    values = read_config()
    if changes:
        if os.geteuid() != 0:
            raise Failure("changing privacy choices needs administrator rights (run it with sudo)")
        was_crash_reports = values["crash_reports"]
        values.update(changes)
        write_config(values)
        if values["crash_reports"] and not was_crash_reports:
            # Only crashes from now on: never send what happened while off.
            STATE.mkdir(parents=True, exist_ok=True)
            CRASHES_SENT.write_text(_now() + "\n")
        if not values["crash_reports"]:
            CRASHES_SENT.unlink(missing_ok=True)
        if values["telemetry"] or values["crash_reports"]:
            if not INSTALL_ID.exists():
                STATE.mkdir(parents=True, exist_ok=True)
                INSTALL_ID.write_text(str(uuid.uuid4()) + "\n")
        else:
            # Opting out deletes the random ID, so a later opt-in starts fresh.
            for path in (INSTALL_ID, TELEMETRY_SENT):
                path.unlink(missing_ok=True)
        if not values["telemetry"]:
            TELEMETRY_SENT.unlink(missing_ok=True)
    text = (
        f"Telemetry: {'on' if values['telemetry'] else 'off'}. "
        f"Crash reports: {'on' if values['crash_reports'] else 'off'}."
    )
    out.event("privacy", text, telemetry=values["telemetry"], crash_reports=values["crash_reports"])
    return EXIT_OK


# --- Sending (daily timer, as root) ----------------------------------------------------


def _post(path: str, payload: dict) -> int:
    data = json.dumps(payload).encode()
    request = urllib.request.Request(
        API + path,
        data=data,
        method="POST",
        headers={"Content-Type": "application/json", "User-Agent": f"Klevix/{version_string()}"},
    )
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            return response.status
    except urllib.error.HTTPError as exc:
        return exc.code
    except (urllib.error.URLError, OSError):
        return 0


def _disk_kind() -> str:
    root = capture(["findmnt", "-n", "-o", "SOURCE", "/"]).strip()
    disk = capture(["lsblk", "-n", "-s", "-o", "NAME,TYPE,ROTA,TRAN", root]).splitlines() if root else []
    for line in disk:
        fields = line.split()
        if len(fields) >= 3 and fields[1] == "disk":
            if fields[0].lstrip("└─├│ ").startswith("nvme"):
                return "nvme"
            return "hdd" if fields[2] == "1" else "ssd"
    return "unknown"


def _boot_seconds() -> float | None:
    line = capture(["systemd-analyze", "time"]).splitlines()
    match = re.search(r"=\s*(?:(\d+)min\s*)?([\d.]+)s", line[0]) if line else None
    if not match:
        return None
    return round(int(match.group(1) or 0) * 60 + float(match.group(2)), 2)


def _locale() -> str:
    for path in ("/etc/default/locale", "/etc/locale.conf"):
        try:
            for line in Path(path).read_text().splitlines():
                if line.startswith("LANG="):
                    return line[5:].strip().strip('"').split(".")[0]
        except OSError:
            continue
    return ""


def telemetry_payload(install_id: str) -> dict:
    from . import doctor

    report = doctor.collect()
    meminfo = {}
    for line in Path("/proc/meminfo").read_text().splitlines():
        key, _, value = line.partition(":")
        meminfo[key] = int(value.split()[0]) if value.split() else 0
    return {
        "install_id": install_id,
        "klevix_version": report["version"],
        "hardware": {
            "cpu": re.sub(r"\s*\(\d+ threads\)$", "", report["cpu"]),
            "gpu": report["gpu"][0] if report["gpu"] else "unknown",
            "ram_gb": round(meminfo.get("MemTotal", 0) / 1024 / 1024),
            "disk": _disk_kind(),
        },
        "boot_seconds": _boot_seconds(),
        "idle_ram_mb": round((meminfo.get("MemTotal", 0) - meminfo.get("MemAvailable", 0)) / 1024),
        "locale": _locale(),
        "lite_mode": report["lite_mode"],
    }


def scrub(text: str) -> str:
    """Remove home paths, user names, IP addresses and host names from crash text."""
    users = set()
    try:
        for line in Path("/etc/passwd").read_text().splitlines():
            fields = line.split(":")
            if len(fields) > 5 and fields[5].startswith("/home/"):
                users.add(fields[0])
    except OSError:
        pass
    text = re.sub(r"/(home|media|run/media|var/home)/[^/\s]+", r"/\1/USER", text)
    text = re.sub(r"\b\d{1,3}(?:\.\d{1,3}){3}\b", "IP", text)

    def ipv6(match: re.Match) -> str:
        try:
            ipaddress.IPv6Address(match.group(0).split("%")[0])
        except ValueError:
            return match.group(0)
        return "IP"

    # Any token of hex groups with at least two colons, compressed ("fe80::1") or not.
    text = re.sub(r"(?<![\w:])[0-9A-Fa-f]{0,4}(?::[0-9A-Fa-f]{0,4}){2,7}(?:%\w+)?(?![\w:])", ipv6, text)
    hostname = socket.gethostname()
    if hostname:
        text = text.replace(hostname, "HOST")
    for user in sorted(users, key=len, reverse=True):
        if len(user) < 2:
            continue  # a one-letter name would blank out ordinary words
        text = re.sub(rf"(?<![\w.-]){re.escape(user)}(?![\w.-])", "USER", text)
    return text


def signal_name(sig) -> str:
    """'SIGSEGV' from coredumpctl's signal number (or name)."""
    try:
        return signal.Signals(int(sig)).name
    except (TypeError, ValueError):
        text = str(sig or "").strip().upper()
        return text if text.startswith("SIG") else (f"SIG{text}" if text else "crash")


def _now() -> str:
    return datetime.now(UTC).strftime("%Y-%m-%d %H:%M:%S UTC")


def crash_reports(since: str) -> list[dict]:
    """Crashes of Klevix desktop components since an ISO timestamp, ready to send."""
    listing = capture(["coredumpctl", "--json=short", "--no-pager", "list", "--since", since])
    try:
        entries = json.loads(listing or "[]")
    except json.JSONDecodeError:
        return []
    reports = []
    for entry in entries:
        if len(reports) >= 10:
            break
        exe = Path(str(entry.get("exe", ""))).name
        component = COMPONENTS.get(exe)
        if not component:
            continue
        info = capture(["coredumpctl", "info", "--no-pager", str(entry.get("pid", ""))])
        stack = [line.strip() for line in info.splitlines() if re.match(r"\s*#\d+\s", line)][:30]
        sig_name = signal_name(entry.get("sig"))
        reports.append(
            {
                "klevix_version": version_string(),
                "component": component,
                "error_type": sig_name,
                "message": scrub(f"{exe} stopped with {sig_name}"),
                "stack": scrub("\n".join(stack)),
                "context": {"kernel": os.uname().release},
            }
        )
    return reports


def send_scheduled(out: Output) -> int:
    """Run by klevix-telemetry.service once a day; does nothing while opted out."""
    values = read_config()
    if not (values["telemetry"] or values["crash_reports"]):
        out.event("privacy", "Nothing to send: telemetry and crash reports are off.")
        return EXIT_OK
    install_id = INSTALL_ID.read_text().strip() if INSTALL_ID.exists() else ""
    if values["telemetry"] and install_id:
        today = date.today().isoformat()
        last = TELEMETRY_SENT.read_text().strip() if TELEMETRY_SENT.exists() else ""
        if last != today:
            status = _post("/telemetry", telemetry_payload(install_id))
            if status in (200, 201, 204):
                TELEMETRY_SENT.write_text(today + "\n")
            out.event("telemetry", f"Telemetry sent (HTTP {status}).", status=status)
    if values["crash_reports"]:
        now = _now()
        since = CRASHES_SENT.read_text().strip() if CRASHES_SENT.exists() else ""
        delivered = True
        if since:
            for report in crash_reports(since):
                status = _post("/crash-reports", report)
                out.event("crash-report", f"Crash report sent (HTTP {status}).", status=status)
                delivered = delivered and 200 <= status < 300
        # Move on only when everything arrived (or nothing was due); otherwise
        # try the same crashes again tomorrow.
        if delivered:
            STATE.mkdir(parents=True, exist_ok=True)
            CRASHES_SENT.write_text(now + "\n")
    return EXIT_OK
