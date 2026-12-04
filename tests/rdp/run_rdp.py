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

1. a wrong password is refused,
2. the right password signs in, the client offering NLA and TLS the way the
   Windows client does,
3. the client shows the desktop (a screenshot of the client, checked for more
   than a blank screen), without anyone answering a prompt on the guest,
4. after disconnecting, signing in again (twice) works and shows the desktop.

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


def signed_in_with_desktop(vm: VM, checks: dict, notes: dict, label: str) -> None:
    try:
        vm.expect(r'Signed in: "?' + USER, 90)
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

            # 1. A wrong password is refused.
            connect("not-the-password", "/sec:tls", "client-wrong.log")
            try:
                vm.expect(r'Sign-in refused for "?' + USER, 60)
                checks["wrong_password_refused"] = True
            except VMError:
                checks["wrong_password_refused"] = False
            disconnect()
            time.sleep(3)

            # 2 and 3. The right password; NLA and TLS offered like the Windows client.
            connect(PASSWORD, "", "client.log")
            signed_in_with_desktop(vm, checks, notes, "first")
            try:
                vm.screenshot(args.out / "guest.png")
            except (VMError, OSError, ValueError) as exc:
                notes["guest_screenshot"] = str(exc)
            disconnect()
            time.sleep(8)

            # 4. Again, twice, after the earlier sessions closed.
            for label in ("again", "third"):
                connect(PASSWORD, "", f"client-{label}.log")
                signed_in_with_desktop(vm, checks, notes, label)
                disconnect()
                time.sleep(8)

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
