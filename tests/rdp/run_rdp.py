#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Remote desktop end to end: sign in to an installed Klevix over RDP.

The disk comes from an autoinstall run with --rdp-test (a test user with
automatic sign-in, like a machine without a screen, and the guest helper that
turns remote desktop on the way Klevix Settings does). Port 3389 of the guest
is forwarded to the host. With a real RDP client (FreeRDP 3 under Xvfb):

1. a wrong password is refused,
2. the right password signs in, with the client offering NLA and TLS the way
   the Windows Remote Desktop client does,
3. the client shows the desktop (a screenshot of the client window, checked
   for more than a blank screen), without anyone answering a prompt on the
   guest's screen.

Writes rdp.json, the client and guest screenshots and the logs to --out, and
the result to the GitHub job summary. Exit status 1: a check failed.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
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


def client(password: str, extra: list[str], log: Path) -> subprocess.Popen:
    """Start the FreeRDP client in the Xvfb display, full window."""
    cmd = [
        shutil.which("xfreerdp3") or "xfreerdp3",
        f"/v:127.0.0.1:{PORT}",
        f"/u:{USER}",
        f"/p:{password}",
        "/cert:ignore",
        "/size:1280x800",
        "/log-level:INFO",
        *extra,
    ]
    env = dict(os.environ, DISPLAY=DISPLAY)
    return subprocess.Popen(cmd, env=env, stdout=log.open("w"), stderr=subprocess.STDOUT)


def unique_colours(png: Path) -> int:
    out = subprocess.run(["identify", "-format", "%k", str(png)], capture_output=True, text=True)
    return int(out.stdout.strip() or 0)


def client_screenshot(png: Path) -> None:
    xwd = subprocess.run(["xwd", "-root", "-silent", "-display", DISPLAY], capture_output=True, check=True)
    subprocess.run(["convert", "xwd:-", str(png)], input=xwd.stdout, check=True)


def stop(proc: subprocess.Popen) -> int:
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(10)
        except subprocess.TimeoutExpired:
            proc.kill()
    return proc.wait()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--disk", required=True, type=Path)
    parser.add_argument("--out", type=Path, default=Path("out/test/rdp"))
    parser.add_argument("--passphrase", default="klevix-ci-passphrase")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)

    xvfb = subprocess.Popen(["Xvfb", DISPLAY, "-screen", "0", "1280x800x24", "-nolisten", "tcp"])
    checks: dict[str, bool] = {}
    notes: dict[str, str] = {}
    cfg = VMConfig(firmware="uefi", memory_mb=4096, disks=[args.disk], qmp=True,
                   hostfwd=[f"tcp:127.0.0.1:{PORT}-:3389"])  # fmt: skip
    try:
        with VM(cfg, args.out / "rdp.serial.log") as vm:
            vm.expect(r"(Please unlock disk|Enter passphrase for)", 300)
            vm.send(args.passphrase + "\n")

            match = vm.expect(r"KLEVIX-RDP-ON (.*)\n", 900)
            notes["turn_on"] = match.group(1)[:500]
            try:
                event = json.loads(match.group(1))
            except ValueError:
                event = {"error": match.group(1)}
            checks["turned_on"] = event.get("event") == "done"
            vm.expect(r"KLEVIX-RDP-READY\n", 120)
            checks["listening"] = True

            # 1. A wrong password is refused.
            wrong = client("not-the-password", ["/sec:tls"], args.out / "client-wrong.log")
            try:
                vm.expect(r"Sign-in refused for " + USER, 60)
                checks["wrong_password_refused"] = True
            except VMError:
                checks["wrong_password_refused"] = False
            stop(wrong)
            time.sleep(3)

            # 2. The right password, NLA and TLS offered like the Windows client.
            right = client(PASSWORD, [], args.out / "client.log")
            try:
                vm.expect(r"Signed in: " + USER, 90)
                checks["signed_in"] = True
            except VMError:
                checks["signed_in"] = False

            # 3. The desktop arrives in the client, nobody answered a prompt.
            time.sleep(25)
            shot = args.out / "client.png"
            try:
                client_screenshot(shot)
                colours = unique_colours(shot)
                notes["client_colours"] = str(colours)
                checks["desktop_shown"] = right.poll() is None and colours > 64
            except (subprocess.CalledProcessError, ValueError) as exc:
                notes["client_screenshot"] = str(exc)
                checks["desktop_shown"] = False
            try:
                vm.screenshot(args.out / "guest.png")
            except (VMError, OSError, ValueError) as exc:
                notes["guest_screenshot"] = str(exc)
            checks["no_prompt_on_guest"] = "Permission not granted" not in vm.output
            notes["client_exit"] = str(stop(right))
    except VMError as exc:
        notes["error"] = str(exc)
        print(f"rdp run failed: {exc} (serial log: {args.out / 'rdp.serial.log'})", file=sys.stderr)
    finally:
        xvfb.terminate()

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
