# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Parse probe results and evaluate them against the performance budget.

Definitions (also in docs/performance.md):
  idle RAM         MemTotal - MemAvailable, measured `settle_s` seconds after
                   the desktop process started and systemd finished starting.
  boot to desktop  kernel start to the start of the desktop process
                   (plasmashell). Firmware and boot loader time are reported
                   separately: they depend on the machine, not on Klevix.
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path

MARKER = "KLEVIX-BUDGET-RESULT"
_DURATION = re.compile(r"(?:(\d+)min\s*)?([\d.]+)(ms|s)\s+\((\w[\w-]*)\)")


@dataclass
class Check:
    name: str
    value: float
    limit: float
    unit: str

    @property
    def ok(self) -> bool:
        return self.value <= self.limit


def load_limits(path: Path, profile: str) -> dict[str, float]:
    data = json.loads(path.read_text())
    return data["profiles"][profile]


def parse_probe_line(serial_output: str) -> dict:
    """Return the JSON payload of the last probe line in the serial output."""
    payload = None
    for line in serial_output.splitlines():
        index = line.find(MARKER)
        if index >= 0:
            payload = line[index + len(MARKER) :].strip()
    if payload is None:
        raise ValueError("no probe result in the serial output")
    result = json.loads(payload)
    if "error" in result:
        raise ValueError(f"probe reported an error: {result['error']}")
    return result


def parse_systemd_analyze(line: str) -> dict[str, float]:
    """Turn `systemd-analyze time` output into seconds per phase."""
    phases: dict[str, float] = {}
    for minutes, number, unit, phase in _DURATION.findall(line):
        seconds = float(number) / (1000 if unit == "ms" else 1)
        seconds += int(minutes or 0) * 60
        phases[phase] = round(seconds, 3)
    return phases


def evaluate(result: dict, limits: dict[str, float], install_min: float | None = None) -> list[Check]:
    used_mb = (result["mem_total_kb"] - result["mem_available_kb"]) / 1024
    checks = [
        Check("Idle RAM", round(used_mb, 1), limits["idle_ram_mb"], "MB"),
        Check("Boot to desktop", float(result["desktop_start_s"]), limits["boot_to_desktop_s"], "s"),
    ]
    if install_min is not None:
        checks.append(Check("Install time", round(install_min, 2), limits["install_min"], "min"))
    return checks


def render_markdown(result: dict, checks: list[Check], profile: str) -> str:
    phases = parse_systemd_analyze(result.get("systemd_analyze", ""))
    lines = [
        f"### Performance budget ({profile})",
        "",
        "| Metric | Measured | Limit | Result |",
        "| --- | --- | --- | --- |",
    ]
    for c in checks:
        lines.append(f"| {c.name} | {c.value} {c.unit} | {c.limit} {c.unit} | {'pass' if c.ok else 'FAIL'} |")
    if phases:
        lines += ["", "Boot phases (systemd-analyze): " + ", ".join(f"{k} {v} s" for k, v in phases.items())]
    errors = result.get("qml_errors") or []
    lines += ["", f"Klevix widget errors (QML): {len(errors)}"]
    lines += [f"- `{e}`" for e in errors]
    services = result.get("services") or []
    if services:
        lines += ["", "| Running service | Memory |", "| --- | --- |"]
        for s in services:
            lines.append(f"| {s['unit']} | {s['bytes'] / 1048576:.1f} MiB |")
    return "\n".join(lines) + "\n"
