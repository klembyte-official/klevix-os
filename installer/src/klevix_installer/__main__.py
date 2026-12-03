# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Entry point: `python3 -m klevix_installer`.

Without an autoinstall file, or with `interactive: true`, the Textual UI runs.
With an unattended autoinstall file, the install runs headless and reports
progress on the console and the serial port (KLEVIX-INSTALL-* lines, read by
the CI tests).
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
from pathlib import Path

from .autoinstall import Autoinstall, discover
from .engine import Installer, InstallError
from .hardware import probe
from .log import DEFAULT_PATH, InstallLog
from .model import ConfigError, InstallConfig
from .runner import Runner

SERIAL = "/dev/ttyS0"


def serial(line: str) -> None:
    """Machine-readable status on the first serial port, when there is one."""
    try:
        with open(SERIAL, "w") as fh:
            fh.write(line + "\n")
    except OSError:
        pass


def run_headless(auto: Autoinstall, log: InstallLog, dry_run: bool) -> int:
    print(f"Klevix autoinstall from {auto.source}", flush=True)
    serial(f"KLEVIX-INSTALL-START source={auto.source}")
    machine = probe()
    last = {"pct": -1}

    def progress(fraction: float, title: str) -> None:
        pct = int(fraction * 100)
        if pct != last["pct"]:
            last["pct"] = pct
            print(f"[{pct:3d}%] {title}", flush=True)
            serial(f"KLEVIX-INSTALL-PROGRESS {pct} {title}")

    try:
        installer = Installer(
            auto.config,
            machine,
            Runner(log, dry_run=dry_run),
            progress,
            autoinstall_dir=auto.directory,
            log_file=log.path,
        )
        installer.run()
    except Exception as exc:  # every failure is reported on the console and the serial port
        if not isinstance(exc, InstallError | ConfigError | LookupError | ValueError):
            log(f"unexpected error: {exc!r}")
        print(f"\nThe install failed: {exc}\nLog: {log.path}", flush=True)
        serial(f"KLEVIX-INSTALL-FAILED {(str(exc) or repr(exc)).splitlines()[0]}")
        for line in log.lines[-40:]:
            serial("  " + line)
        return 1

    serial(f"KLEVIX-INSTALL-DONE seconds={installer.elapsed:.0f}")
    for note in installer.notes:
        print("Note: " + note, flush=True)
    finish = auto.config.finish
    if finish == "wait":
        input("Klevix is installed. Remove the installation medium and press Enter to restart. ")
        finish = "reboot"
    if not dry_run:
        subprocess.run(["systemctl", finish], check=False)
    return 0


def resume(preset: InstallConfig | None, path: Path, log: InstallLog) -> tuple[InstallConfig, int]:
    """Apply the language page values saved before the window restarted."""
    cfg = preset or InstallConfig()
    try:
        state = json.loads(path.read_text())
        cfg.locale = state["locale"]
        cfg.keyboard.layout, cfg.keyboard.variant = state["layout"], state["variant"]
        cfg.timezone = state["timezone"]
    except (OSError, ValueError, KeyError, TypeError) as exc:
        log(f"cannot resume from {path}: {exc}")
        return cfg, 0
    finally:
        path.unlink(missing_ok=True)
    return cfg, 1


def main() -> int:
    parser = argparse.ArgumentParser(prog="klevix-installer")
    parser.add_argument("--dry-run", action="store_true", help="show what would happen, change nothing")
    parser.add_argument("--autoinstall", type=Path, help="use this autoinstall file instead of searching")
    parser.add_argument("--log", default=DEFAULT_PATH)
    parser.add_argument(
        "--gui", action="store_true", help="the graphical installer (Qt Quick) instead of text"
    )
    parser.add_argument(
        "--resume",
        type=Path,
        help="graphical installer: continue after the language page with the values saved in this file",
    )
    parser.add_argument(
        "--unattended-only",
        action="store_true",
        help="run an unattended autoinstall if there is one, else exit with status 10 (used by the launcher)",
    )
    args = parser.parse_args()

    log = InstallLog(args.log)
    log(f"klevix-installer started (pid {os.getpid()}, dry-run={args.dry_run})")

    try:
        if args.autoinstall:
            from .autoinstall import _load_file

            auto = _load_file(args.autoinstall)
        else:
            auto = discover()
    except (ConfigError, OSError) as exc:
        print(f"The autoinstall file cannot be used: {exc}", file=sys.stderr)
        serial(f"KLEVIX-INSTALL-FAILED autoinstall: {exc}")
        log(f"autoinstall error: {exc}")
        time.sleep(5)
        auto = None

    if auto is not None:
        log(f"autoinstall: {auto.source} (interactive={auto.interactive})")
        if not auto.interactive:
            return run_headless(auto, log, args.dry_run)
    if args.unattended_only:
        return 10

    if args.gui:
        from .gui.app import run as run_gui

        preset = auto.config if auto else None
        start_step = 0
        if args.resume and args.resume.exists():
            preset, start_step = resume(preset, args.resume, log)
        return run_gui(log, dry_run=args.dry_run, preset=preset, start_step=start_step)

    from .ui.app import InstallerApp

    app = InstallerApp(log=log, dry_run=args.dry_run, preset=auto.config if auto else None)
    app.run()
    return app.return_code or 0


if __name__ == "__main__":
    sys.exit(main())
