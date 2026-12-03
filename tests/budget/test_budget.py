# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte

import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from budget import (
    evaluate,
    load_limits,
    parse_probe_line,
    parse_systemd_analyze,
    render_markdown,
)

LIMITS = {"idle_ram_mb": 600, "boot_to_desktop_s": 5.0, "install_min": 10}

PROBE = {
    "mem_total_kb": 4_000_000,
    "mem_available_kb": 3_600_000,
    "desktop_start_s": 3.42,
    "systemd_analyze": "Startup finished in 1.502s (firmware) + 312ms (loader) + 1.104s (kernel)"
    " + 2.215s (userspace) = 5.133s",
    "lite": False,
    "services": [{"unit": "NetworkManager.service", "bytes": 12_582_912}],
    "processes": [],
}


class ParseTests(unittest.TestCase):
    def test_takes_last_probe_line_amid_console_noise(self):
        serial = "\n".join(
            [
                "[    1.0] systemd[1]: Started foo.",
                'KLEVIX-BUDGET-RESULT {"mem_total_kb": 1, "mem_available_kb": 0, "desktop_start_s": 9}',
                "garbage KLEVIX-BUDGET-RESULT " + json.dumps(PROBE),
            ]
        )
        self.assertEqual(parse_probe_line(serial)["desktop_start_s"], 3.42)

    def test_missing_marker_raises(self):
        with self.assertRaises(ValueError):
            parse_probe_line("no result here")

    def test_probe_error_raises(self):
        with self.assertRaisesRegex(ValueError, "desktop did not start"):
            parse_probe_line('KLEVIX-BUDGET-RESULT {"error": "desktop did not start"}')

    def test_systemd_analyze_phases(self):
        phases = parse_systemd_analyze(PROBE["systemd_analyze"])
        self.assertEqual(phases["firmware"], 1.502)
        self.assertEqual(phases["loader"], 0.312)
        self.assertEqual(phases["userspace"], 2.215)

    def test_systemd_analyze_minutes(self):
        self.assertEqual(parse_systemd_analyze("1min 2.5s (userspace)")["userspace"], 62.5)


class GateTests(unittest.TestCase):
    def test_within_budget(self):
        checks = evaluate(PROBE, LIMITS)
        self.assertTrue(all(c.ok for c in checks))
        self.assertAlmostEqual(checks[0].value, 390.6, places=1)

    def test_ram_over_budget_fails(self):
        heavy = {**PROBE, "mem_available_kb": PROBE["mem_total_kb"] - 700 * 1024}
        ram = evaluate(heavy, LIMITS)[0]
        self.assertFalse(ram.ok)

    def test_limit_itself_passes(self):
        exact = {**PROBE, "desktop_start_s": 5.0}
        self.assertTrue(evaluate(exact, LIMITS)[1].ok)

    def test_install_time_gated_when_given(self):
        checks = evaluate(PROBE, LIMITS, install_min=11.5)
        self.assertEqual(checks[-1].name, "Install time")
        self.assertFalse(checks[-1].ok)

    def test_report_marks_failures(self):
        heavy = {**PROBE, "mem_available_kb": 0}
        report = render_markdown(heavy, evaluate(heavy, LIMITS), "default")
        self.assertIn("FAIL", report)
        self.assertIn("NetworkManager.service | 12.0 MiB", report)

    def test_shipped_limits_match_the_release_gate(self):
        limits = load_limits(Path(__file__).resolve().parent / "budget.json", "default")
        self.assertEqual(limits, LIMITS)


if __name__ == "__main__":
    unittest.main()
