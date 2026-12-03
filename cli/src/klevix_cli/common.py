# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Output, privileges and process helpers shared by the commands.

Every command prints plain text for people, or JSON lines with --json for
Klevix Center: {"event": "...", ...}. Exit codes: 0 done, 1 failed,
2 usage error, 3 needs confirmation (with --json and no --yes), 4 nothing to do.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

EXIT_OK, EXIT_FAILED, EXIT_USAGE, EXIT_CONFIRM, EXIT_NOTHING = 0, 1, 2, 3, 4

ORANGE = "\033[38;2;255;122;47m"
BOLD = "\033[1m"
RESET = "\033[0m"


class Output:
    def __init__(self, json_mode: bool = False):
        self.json = json_mode
        self.color = sys.stdout.isatty() and os.environ.get("NO_COLOR") is None

    def event(self, event: str, text: str = "", **data) -> None:
        if self.json:
            print(json.dumps({"event": event, "message": text, **data}), flush=True)
        elif text:
            print(text, flush=True)

    def step(self, text: str) -> None:
        if self.json:
            self.event("step", text)
        else:
            arrow = f"{ORANGE}{BOLD}==>{RESET}" if self.color else "==>"
            print(f"{arrow} {text}", flush=True)

    def error(self, text: str) -> None:
        if self.json:
            self.event("error", text)
        else:
            print(f"klevix: {text}", file=sys.stderr, flush=True)


class Failure(Exception):
    """A command failed; the message is for the user."""


def require_root(argv: list[str]) -> None:
    """Re-run the command with sudo when it needs root."""
    if os.geteuid() == 0:
        return
    sudo = shutil.which("sudo")
    if not sudo:
        raise Failure("this needs administrator rights; run it as root")
    os.execv(sudo, [sudo, "--", "/usr/bin/klevix", *argv])


def run(cmd: list[str], *, quiet: bool = False, check: bool = True, env: dict | None = None) -> int:
    """Run a command with its output passed through (unless quiet)."""
    proc = subprocess.run(
        cmd,
        stdout=subprocess.DEVNULL if quiet else None,
        stderr=subprocess.DEVNULL if quiet else None,
        env={**os.environ, **(env or {})},
    )
    if check and proc.returncode != 0:
        raise Failure(f"'{' '.join(cmd)}' failed with exit code {proc.returncode}")
    return proc.returncode


def capture(cmd: list[str], check: bool = False) -> str:
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.SubprocessError) as exc:
        if check:
            raise Failure(f"'{' '.join(cmd)}' failed: {exc}") from None
        return ""
    if check and proc.returncode != 0:
        raise Failure(f"'{' '.join(cmd)}' failed: {proc.stderr.strip()}")
    return proc.stdout


def os_release(path: str = "/etc/os-release") -> dict[str, str]:
    values: dict[str, str] = {}
    try:
        for line in Path(path).read_text().splitlines():
            if "=" in line and not line.startswith("#"):
                key, value = line.split("=", 1)
                values[key] = value.strip().strip('"')
    except OSError:
        pass
    return values


def version_string(release: dict[str, str] | None = None) -> str:
    """ "1.0-alpha1 (26.12)", the form bug reports and telemetry use."""
    release = release if release is not None else os_release()
    return release.get("VERSION", "unknown")


def confirm(out: Output, question: str, assume_yes: bool) -> bool:
    if assume_yes:
        return True
    if out.json or not sys.stdin.isatty():
        out.event("confirm", question)
        return False
    answer = input(f"{question} [Y/n] ").strip().lower()
    return answer in ("", "y", "yes")
