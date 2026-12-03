#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Boot the ISO in QEMU under each firmware and wait for the installer.

The ISO's installer reports KLEVIX-INSTALLER-READY on the serial console once
it owns tty1. Passing means: the boot menu times out into the default entry,
the kernel and live system come up, and the installer starts.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from vm import VMConfig, VMError, wait_for

MARKER = r"KLEVIX-INSTALLER-READY"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--iso", required=True, type=Path)
    parser.add_argument(
        "--firmware",
        action="append",
        choices=["bios", "uefi", "uefi-secureboot"],
        help="firmware to test (repeatable; default: bios, uefi, uefi-secureboot)",
    )
    parser.add_argument("--timeout", type=float, default=300)
    parser.add_argument("--logs", type=Path, default=Path("out/test"))
    args = parser.parse_args()

    if not args.iso.is_file():
        parser.error(f"{args.iso} does not exist")

    results = []
    for firmware in args.firmware or ["bios", "uefi", "uefi-secureboot"]:
        cfg = VMConfig(firmware=firmware, memory_mb=2048, iso=args.iso)
        log = args.logs / f"smoke-{firmware}.serial.log"
        try:
            _, seconds, _ = wait_for(cfg, MARKER, args.timeout, log_copy=log)
            results.append({"firmware": firmware, "ok": True, "seconds": round(seconds, 1)})
            print(f"PASS {firmware}: installer ready after {seconds:.1f} s")
        except VMError as exc:
            results.append({"firmware": firmware, "ok": False, "error": str(exc)})
            print(f"FAIL {firmware}: {exc} (serial log: {log})")

    args.logs.mkdir(parents=True, exist_ok=True)
    (args.logs / "smoke.json").write_text(json.dumps(results, indent=2) + "\n")
    return 0 if all(r["ok"] for r in results) else 1


if __name__ == "__main__":
    sys.exit(main())
