#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Remote desktop end to end: sign in to an installed Klevix over RDP.

The disk comes from an autoinstall run with --rdp-test (a test user with
automatic sign-in, like a machine without a screen, and the guest helper that
turns remote desktop on the way Klevix Settings does). Port 3389 of the guest
is forwarded to the host. The RDP client is Debian 13's FreeRDP 3 (with H.264,
like the Windows Remote Desktop client) in a container on the host network,
drawing into Xvfb:

1. after a sign-in on the guest (the helper signs in with sudo, through the
   real PAM stack), the hash Windows sign-in (NLA) needs is there,
2. a wrong password is refused, with NLA (as the Windows client signs in)
   and with TLS,
3. the right password signs in with NLA, offering NLA and TLS the way the
   Windows client does, and the client shows the desktop (a screenshot of
   the client, checked for more than a blank screen), without anyone
   answering a prompt on the guest,
4. after disconnecting, signing in again (twice) works and shows the desktop,
5. TLS sign-in (other RDP apps) works too and shows the desktop.

Writes rdp.json, the client and guest screenshots and the logs to --out, and
the result to the GitHub job summary. Exit status 1: a check failed.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "qemu"))

from vm import VM, VMConfig, VMError  # noqa: E402

USER = "klevix-ci"
PASSWORD = "klevix-ci-password"
PORT = 13389
DISPLAY = ":99"
CONTAINER = "klevix-rdp-client"
IMAGE = "debian:trixie"


def docker(*args: str, check: bool = True, **kwargs) -> subprocess.CompletedProcess:
    return subprocess.run(["docker", *args], check=check, text=True, **kwargs)


def in_client(command: str, check: bool = True) -> subprocess.CompletedProcess:
    """Run a shell command in the client container (with the Xvfb display)."""
    return docker("exec", "-e", f"DISPLAY={DISPLAY}", CONTAINER, "sh", "-c", command,
                  check=check, capture_output=True)  # fmt: skip


def start_client_container(out: Path) -> None:
    docker("rm", "-f", CONTAINER, check=False, capture_output=True)
    docker("run", "-d", "--rm", "--name", CONTAINER, "--network", "host",
           "-v", f"{out.resolve()}:/out", IMAGE, "sleep", "infinity", capture_output=True)  # fmt: skip
    in_client(
        "apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "
        "--no-install-recommends freerdp3-x11 xvfb x11-apps imagemagick procps >/dev/null"
    )
    docker("exec", "-d", CONTAINER, "Xvfb", DISPLAY, "-screen", "0", "1280x800x24", "-nolisten", "tcp")
    time.sleep(2)


def connect(password: str, extra: str, log: str) -> None:
    """Start the FreeRDP client in the background (its log in out/<log>)."""
    docker("exec", "-d", "-e", f"DISPLAY={DISPLAY}", CONTAINER, "sh", "-c",
           f"xfreerdp3 /v:127.0.0.1:{PORT} /u:{USER} /p:'{password}' /cert:ignore "
           f"/size:1280x800 -suppress-output /log-level:INFO {extra} >/out/{log} 2>&1")  # fmt: skip


def disconnect() -> None:
    in_client("pkill -x xfreerdp3; sleep 2; pkill -9 -x xfreerdp3", check=False)


def client_running() -> bool:
    return in_client("pgrep -x xfreerdp3", check=False).returncode == 0


def client_screenshot(name: str) -> int:
    """Screenshot of the client display into out/<name>; its number of colours."""
    in_client(f"xwd -root -silent | convert xwd:- /out/{name}")
    colours = in_client(f"identify -format %k /out/{name}").stdout.strip()
    return int(colours or 0)


SIGNED_IN_NLA = r'Signed in with Windows sign-in \(NLA\): "?' + USER
SIGNED_IN_TLS = r'Signed in: "?' + USER


def signed_in_with_desktop(vm: VM, checks: dict, notes: dict, label: str, pattern: str) -> None:
    try:
        vm.expect(pattern, 90)
        checks[f"{label}_signed_in"] = True
    except VMError:
        checks[f"{label}_signed_in"] = False
        return
    time.sleep(25)
    colours = client_screenshot(f"{label}.png")
    notes[f"{label}_colours"] = str(colours)
    checks[f"{label}_desktop_shown"] = client_running() and colours > 64


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--disk", required=True, type=Path)
    parser.add_argument("--out", type=Path, default=Path("out/test/rdp"))
    parser.add_argument("--passphrase", default="klevix-ci-passphrase")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)

    checks: dict[str, bool] = {}
    notes: dict[str, str] = {}
    start_client_container(args.out)
    cfg = VMConfig(firmware="uefi", memory_mb=4096, disks=[args.disk], qmp=True,
                   hostfwd=[f"tcp:127.0.0.1:{PORT}-:3389"])  # fmt: skip
    try:
        with VM(cfg, args.out / "rdp.serial.log") as vm:
            vm.expect(r"(Please unlock disk|Enter passphrase for)", 300)
            vm.send(args.passphrase + "\n")

            match = vm.expect(r"KLEVIX-RDP-ON (.*)\n", 900)
            notes["turn_on"] = match.group(1)[:500]
            try:
                checks["turned_on"] = json.loads(match.group(1)).get("event") == "done"
            except ValueError:
                checks["turned_on"] = False
            vm.expect(r"KLEVIX-RDP-READY\n", 120)

            # 1. Windows sign-in is ready after a sign-in on the guest.
            # Up to the end of the line: the serial output can arrive mid-word.
            match = vm.expect(r"KLEVIX-RDP-WINDOWS-READY (\w+)\r?\n", 120)
            checks["windows_sign_in_ready"] = match.group(1) == "yes"

            # 2. A wrong password is refused: with NLA (the client gives up
            # before the session starts), and with TLS.
            connect("not-the-password", "", "client-wrong-nla.log")
            time.sleep(20)
            wrong = (args.out / "client-wrong-nla.log").read_text(errors="replace")
            notes["wrong_nla_client"] = " | ".join(
                line.strip()[-160:] for line in wrong.splitlines() if "ERROR" in line
            )[:600]
            checks["wrong_password_refused_nla"] = (
                not client_running()
                and "Signed in" not in vm.output
                and any(e in wrong for e in ("LOGON_FAILURE", "AUTHENTICATION_FAILED", "ACCESS_DENIED"))
            )
            disconnect()
            time.sleep(3)
            connect("not-the-password", "/sec:tls", "client-wrong.log")
            try:
                vm.expect(r'Sign-in refused for "?' + USER, 60)
                checks["wrong_password_refused_tls"] = True
            except VMError:
                checks["wrong_password_refused_tls"] = False
            disconnect()
            time.sleep(3)

            # 3. The right password; NLA and TLS offered like the Windows client.
            connect(PASSWORD, "", "client.log")
            signed_in_with_desktop(vm, checks, notes, "first", SIGNED_IN_NLA)
            try:
                vm.screenshot(args.out / "guest.png")
            except (VMError, OSError, ValueError) as exc:
                notes["guest_screenshot"] = str(exc)
            disconnect()
            time.sleep(8)

            # 4. Again, twice, after the earlier sessions closed.
            for label in ("again", "third"):
                connect(PASSWORD, "", f"client-{label}.log")
                signed_in_with_desktop(vm, checks, notes, label, SIGNED_IN_NLA)
                disconnect()
                time.sleep(8)

            # 5. TLS sign-in, for RDP apps without NLA.
            connect(PASSWORD, "/sec:tls", "client-tls.log")
            signed_in_with_desktop(vm, checks, notes, "tls", SIGNED_IN_TLS)
            disconnect()
            time.sleep(3)

            checks["no_prompt_on_guest"] = "Permission not granted" not in vm.output
            checks["portal_did_not_crash"] = "xdg-desktop-portal-kde' crashing" not in vm.output
    except VMError as exc:
        notes["error"] = str(exc)
        print(f"rdp run failed: {exc} (serial log: {args.out / 'rdp.serial.log'})", file=sys.stderr)
    finally:
        docker("rm", "-f", CONTAINER, check=False, capture_output=True)

    ok = bool(checks) and all(checks.values()) and "error" not in notes
    (args.out / "rdp.json").write_text(
        json.dumps({"ok": ok, "checks": checks, "notes": notes}, indent=2) + "\n"
    )
    lines = ["### Remote desktop (RDP) end to end", "", "| Check | Result |", "| --- | --- |"]
    lines += [f"| {name} | {'pass' if passed else 'FAIL'} |" for name, passed in checks.items()]
    lines += [""] + [f"- {k}: `{v}`" for k, v in notes.items()]
    text = "\n".join(lines) + "\n"
    print(text)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as fh:
            fh.write(text)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
