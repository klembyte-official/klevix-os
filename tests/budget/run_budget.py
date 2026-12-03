#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Boot an installed Klevix disk image and gate the build on the budget.

The disk must come from an autoinstall run with the budget probe enabled (a
test user with auto-login and klevix-budget-probe.service). Writes
budget.json and budget.md to --out and appends the table to the GitHub job
summary when running in Actions. Exit status 1 means the budget is broken.

With --screenshots DIR, the run continues after the measurement: the probe
opens the desktop's main views one at a time and the screen is saved as a PNG
for each (QEMU screendump over QMP). Screenshots never fail the run.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / "qemu"))

from budget import MARKER, evaluate, load_limits, parse_probe_line, render_markdown  # noqa: E402
from vm import VM, VMConfig, VMError  # noqa: E402


def take_screenshots(vm: VM, out: Path, timeout: float = 300) -> list[Path]:
    """Save one PNG per "KLEVIX-SHOT <name>" line until the probe is done."""
    saved: list[Path] = []
    deadline = time.monotonic() + timeout
    try:
        while True:
            match = vm.expect(r"KLEVIX-SHOT(S-DONE| ([\w.-]+))\n", max(1.0, deadline - time.monotonic()))
            if match.group(1) == "S-DONE":
                break
            name = re.sub(r"[^\w.-]", "_", match.group(2))
            path = out / f"{len(saved) + 1:02d}-{name}.png"
            width, height = vm.screenshot(path)
            saved.append(path)
            print(f"screenshot {path} ({width}x{height})")
    except (VMError, OSError, ValueError) as exc:
        print(f"screenshots stopped: {exc}", file=sys.stderr)
    return saved


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--disk", required=True, type=Path)
    parser.add_argument("--profile", default="default", choices=["default", "lite"])
    parser.add_argument("--memory", type=int, default=4096, help="guest RAM in MiB")
    parser.add_argument("--install-minutes", type=float, help="install duration to gate as well")
    parser.add_argument("--timeout", type=float, default=600)
    parser.add_argument("--limits", type=Path, default=HERE / "budget.json")
    parser.add_argument("--out", type=Path, default=Path("out/test"))
    parser.add_argument("--screenshots", type=Path, help="save screenshots of the desktop here (PNG)")
    parser.add_argument(
        "--passphrase",
        default="klevix-ci-passphrase",
        help="disk passphrase of the test install (empty: the disk is not encrypted)",
    )
    args = parser.parse_args()

    limits = load_limits(args.limits, args.profile)
    args.out.mkdir(parents=True, exist_ok=True)
    cfg = VMConfig(firmware="uefi", memory_mb=args.memory, disks=[args.disk], qmp=bool(args.screenshots))
    try:
        with VM(cfg, args.out / "budget.serial.log") as vm:
            if args.passphrase:
                # The test install encrypts the disk, like a default install.
                vm.expect(r"(Please unlock disk|Enter passphrase for)", 300)
                vm.send(args.passphrase + "\n")
            vm.expect(MARKER + r".*\n", args.timeout)
            result = parse_probe_line(vm.output)
            if args.screenshots:
                take_screenshots(vm, args.screenshots)
    except (VMError, ValueError) as exc:
        print(f"budget run failed: {exc} (serial log: {args.out / 'budget.serial.log'})", file=sys.stderr)
        return 2

    checks = evaluate(result, limits, args.install_minutes)
    report = render_markdown(result, checks, args.profile)

    args.out.mkdir(parents=True, exist_ok=True)
    payload = {
        "profile": args.profile,
        "checks": [{**c.__dict__, "ok": c.ok} for c in checks],
        "probe": result,
    }
    (args.out / "budget.json").write_text(json.dumps(payload, indent=2) + "\n")
    (args.out / "budget.md").write_text(report)
    print(report)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as fh:
            fh.write(report)

    return 0 if all(c.ok for c in checks) else 1


if __name__ == "__main__":
    sys.exit(main())
