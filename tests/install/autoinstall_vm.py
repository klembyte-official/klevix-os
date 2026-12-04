#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Install Klevix unattended in QEMU, then prove it boots, updates and rolls back.

1. Boot the ISO with an empty disk and a small USB stick that holds
   klevix-autoinstall.yaml (encrypted disk, Secure Boot on). The installer
   finds the file, installs, and powers off.
2. Boot the installed disk, type the LUKS passphrase at the prompt. The
   test-only check service verifies the system, runs `klevix update`, rolls
   back to the snapshot taken before it, and powers off.
3. Boot again and confirm the rollback took effect.

Writes out/test/install.json, appends a table to the GitHub job summary and
sets the step output `minutes` (install time) for the budget job.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "qemu"))

from vm import VM, Drive, VMConfig, VMError  # noqa: E402

PASSPHRASE = "klevix-ci-passphrase"
AUTOINSTALL = f"""\
version: 1
locale: en_US.UTF-8
keyboard: {{layout: us, variant: intl}}
timezone: Europe/Amsterdam
network: {{mode: dhcp}}
disk:
  device: largest
  encryption: {{enabled: true, passphrase: {PASSPHRASE}}}
account:
  full_name: Klevix CI
  username: klevix-ci
  password: klevix-ci-password
  hostname: klevix-ci-vm
ssh:
  authorized_keys:
    - ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKlevixCiKeyNotARealKeyJustForTheTest00 ci@klevix
options: {{browser: none, bundle: minimal, nvidia: no}}
# Show the boot (and the LUKS prompt) on the serial port the test reads.
kernel_args: ["console=tty0", "console=ttyS0,115200", "plymouth.enable=0"]
late_commands:
{{late}}
finish: poweroff
"""


def late_commands(helper: str) -> str:
    """Install one test helper (script and unit) into the target and enable it."""
    return (
        f'  - install -D -m 0755 "$KLEVIX_AUTOINSTALL_DIR/{helper}" "$TARGET/usr/local/libexec/{helper}"\n'
        f'  - install -D -m 0644 "$KLEVIX_AUTOINSTALL_DIR/{helper}.service"'
        f' "$TARGET/etc/systemd/system/{helper}.service"\n'
        f'  - chroot "$TARGET" systemctl enable {helper}.service\n'
    )


def make_stick(path: Path, mode: str) -> None:
    """A 16 MB FAT image with the autoinstall file and one test helper.

    The functional run ("check") installs the check service; the budget run
    installs only the budget probe, so nothing else runs while it measures;
    the remote desktop run ("rdp") installs the helper that turns RDP on.
    """
    budget = mode in ("budget", "rdp")  # a desktop with automatic sign-in
    if mode == "budget":
        helper, guest = "klevix-budget-probe", HERE.parent / "budget/guest"
    elif mode == "rdp":
        helper, guest = "klevix-rdp-test", HERE.parent / "rdp/guest"
    else:
        helper, guest = "klevix-test-check", HERE / "guest"
    late = late_commands(helper)
    # Test machines: the Welcome app stays closed (it checks this file).
    late += '  - mkdir -p "$TARGET/etc/klevix" && touch "$TARGET/etc/klevix/no-welcome"\n'
    # ... and the daily jobs stay off, so the update check never holds the apt
    # lock while the test runs its own `klevix update`.
    late += (
        "  - for t in klevix-update-check.timer klevix-telemetry.timer; do "
        'ln -sf /dev/null "$TARGET/etc/systemd/system/$t"; done\n'
    )
    if budget:
        # Measured and tested on the desktop: the test user logs in by itself.
        late += (
            '  - mkdir -p "$TARGET/etc/sddm.conf.d" && '
            "printf '[Autologin]\\nUser=klevix-ci\\nSession=plasma\\n' "
            '> "$TARGET/etc/sddm.conf.d/99-ci-autologin.conf"\n'
        )
    files = {
        "klevix-autoinstall.yaml": AUTOINSTALL.replace("{late}\n", late),
        helper: (guest / helper).read_text(),
        f"{helper}.service": (guest / f"{helper}.service").read_text(),
    }
    subprocess.run(
        ["mkfs.fat", "-C", "-n", "KLEVIXAUTO", str(path), "16384"], check=True, capture_output=True
    )
    with tempfile.TemporaryDirectory() as tmp:
        for name, content in files.items():
            local = Path(tmp, name)
            local.write_text(content)
            subprocess.run(["mcopy", "-i", str(path), str(local), f"::{name}"], check=True)


def unlock(vm: VM, timeout: float) -> None:
    vm.expect(r"(Please unlock disk|Enter passphrase for)", timeout)
    vm.send(PASSPHRASE + "\n")


def result_line(vm: VM, timeout: float) -> dict:
    match = vm.expect(r"KLEVIX-TEST-RESULT (\{.*\})\n", timeout)
    return json.loads(match.group(1))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--iso", required=True, type=Path)
    parser.add_argument("--disk", required=True, type=Path, help="installed disk image to create")
    parser.add_argument("--budget-probe", action="store_true", help="also install the budget probe")
    parser.add_argument("--rdp-test", action="store_true", help="also install the remote desktop test helper")
    parser.add_argument("--logs", type=Path, default=Path("out/test"))
    args = parser.parse_args()

    args.disk.parent.mkdir(parents=True, exist_ok=True)
    args.logs.mkdir(parents=True, exist_ok=True)
    if args.disk.exists():
        args.disk.unlink()
    subprocess.run(
        ["qemu-img", "create", "-f", "qcow2", str(args.disk), "40G"], check=True, capture_output=True
    )
    stick = args.logs / "autoinstall-stick.img"
    stick.unlink(missing_ok=True)
    mode = "budget" if args.budget_probe else "rdp" if args.rdp_test else "check"
    make_stick(stick, mode)
    vars_file = args.logs / "OVMF_VARS.fd"
    vars_file.unlink(missing_ok=True)

    report: dict = {"ok": False}
    try:
        # 1. Install
        cfg = VMConfig(firmware="uefi-secureboot", memory_mb=4096, iso=args.iso, disks=[args.disk],
                       drives=[Drive(stick, "raw", "usb")], vars_file=vars_file)  # fmt: skip
        with VM(cfg, args.logs / "install.serial.log") as vm:
            vm.expect(r"KLEVIX-INSTALL-START", 300)
            started = vm.elapsed
            # Up to the newline: serial output can arrive mid-line.
            match = vm.expect(r"KLEVIX-INSTALL-(DONE seconds=(\d+)|FAILED.*)\n", 1800)
            if match.group(1).startswith("FAILED"):
                raise VMError(f"install failed: {match.group(0)}")
            minutes = (vm.elapsed - started) / 60
            report["install_minutes"] = round(minutes, 2)
            report["installer_seconds"] = int(match.group(2))
            vm.wait_exit(180)
        print(f"Installed in {minutes:.1f} min")
        if mode != "check":
            # The disk is used next by tests/budget/run_budget.py or tests/rdp/run_rdp.py.
            report["ok"] = True
            return 0

        # 2. First boot: checks, update, rollback
        cfg = VMConfig(firmware="uefi-secureboot", memory_mb=4096, disks=[args.disk], vars_file=vars_file)
        with VM(cfg, args.logs / "firstboot.serial.log") as vm:
            unlock(vm, 300)
            first = result_line(vm, 1800)
            vm.wait_exit(180)
        report["first_boot"] = first
        print(json.dumps(first, indent=2))

        # 3. Boot into the rolled-back system
        with VM(cfg, args.logs / "rollback.serial.log") as vm:
            unlock(vm, 300)
            second = result_line(vm, 600)
            vm.wait_exit(180)
        report["after_rollback"] = second
        print(json.dumps(second, indent=2))

        checks = {k: v for k, v in first.items() if isinstance(v, bool)}
        failed = [k for k, v in checks.items() if not v]
        if not second.get("rollback_worked"):
            failed.append("rollback_worked")
        report["failed_checks"] = failed
        report["ok"] = not failed
    except VMError as exc:
        report["error"] = str(exc)
        print(f"FAIL: {exc}", file=sys.stderr)
    finally:
        stick.unlink(missing_ok=True)
        (args.logs / "install.json").write_text(json.dumps(report, indent=2) + "\n")
        summary(report)
        if (out := os.environ.get("GITHUB_OUTPUT")) and "install_minutes" in report:
            with open(out, "a") as fh:
                fh.write(f"minutes={report['install_minutes']}\n")

    return 0 if report["ok"] else 1


def summary(report: dict) -> None:
    lines = ["### Unattended install, first boot, update and rollback", ""]
    if "install_minutes" in report:
        lines.append(
            f"Install time: {report['install_minutes']} min (installer: {report['installer_seconds']} s)"
        )
    first = report.get("first_boot") or {}
    if first:
        lines += ["", "| Check | Result |", "| --- | --- |"]
        for key, value in first.items():
            if isinstance(value, bool):
                lines.append(f"| {key} | {'pass' if value else 'FAIL'} |")
        lines.append(f"| failed units | {first.get('failed_units') or 'none'} |")
    if "after_rollback" in report:
        lines.append(
            f"| rollback worked | {'pass' if report['after_rollback'].get('rollback_worked') else 'FAIL'} |"
        )
    if "error" in report:
        lines += ["", f"Error: `{report['error']}`"]
    text = "\n".join(lines) + "\n"
    print(text)
    if path := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(path, "a") as fh:
            fh.write(text)


if __name__ == "__main__":
    sys.exit(main())
