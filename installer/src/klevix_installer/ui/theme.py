# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Klevix colours for the installer.

The installer runs on the Linux console, which has 16 colours. The launcher
redefines the console palette (see console_palette) so that a few of the
standard VGA colours *are* the Klevix colours; the "klevix-vt" theme then uses
exactly those VGA values, which Rich maps one-to-one onto the redefined
entries. On a true-colour terminal (SSH, development) the "klevix" theme uses
the brand colours directly.
"""

from __future__ import annotations

import os

from textual.theme import Theme

NIGHT = "#0B0F1A"
NIGHT_RAISED = "#151B2B"
SPARK = "#FF7A2F"
EMBER = "#E2581A"
MIST = "#F5F7FB"
MUTED = "#9AA3B5"
RED = "#F2555A"
GREEN = "#3DD68C"
LINE = "#2A3550"

KLEVIX = Theme(
    name="klevix",
    primary=SPARK,
    secondary=EMBER,
    accent=SPARK,
    foreground=MIST,
    background=NIGHT,
    surface=NIGHT_RAISED,
    panel=NIGHT_RAISED,
    error=RED,
    success=GREEN,
    warning=EMBER,
    dark=True,
    variables={
        "muted": MUTED,
        "line": LINE,
        "block-cursor-background": SPARK,
        "block-cursor-foreground": NIGHT,
        "input-selection-background": f"{SPARK} 35%",
        "footer-key-foreground": SPARK,
    },
)

# VGA palette slot -> Klevix colour. The VGA values are what Rich assumes the
# 16 standard colours look like; the console is told to show ours instead.
VGA_TO_KLEVIX = {
    0: ("#000000", NIGHT),  # black
    1: ("#aa0000", RED),  # red
    2: ("#00aa00", GREEN),  # green
    3: ("#aa5500", EMBER),  # brown/yellow
    4: ("#0000aa", LINE),  # blue: borders and selections
    7: ("#aaaaaa", MUTED),  # light grey: secondary text
    8: ("#555555", NIGHT_RAISED),  # dark grey: panels
    11: ("#ffff55", SPARK),  # bright yellow: the accent
    15: ("#ffffff", MIST),  # white: text
}

KLEVIX_VT = Theme(
    name="klevix-vt",
    primary=VGA_TO_KLEVIX[11][0],
    secondary=VGA_TO_KLEVIX[3][0],
    accent=VGA_TO_KLEVIX[11][0],
    foreground=VGA_TO_KLEVIX[15][0],
    background=VGA_TO_KLEVIX[0][0],
    surface=VGA_TO_KLEVIX[8][0],
    panel=VGA_TO_KLEVIX[8][0],
    error=VGA_TO_KLEVIX[1][0],
    success=VGA_TO_KLEVIX[2][0],
    warning=VGA_TO_KLEVIX[3][0],
    dark=True,
    variables={
        "muted": VGA_TO_KLEVIX[7][0],
        "line": VGA_TO_KLEVIX[4][0],
        "block-cursor-background": VGA_TO_KLEVIX[11][0],
        "block-cursor-foreground": VGA_TO_KLEVIX[0][0],
        "input-selection-background": VGA_TO_KLEVIX[4][0],
        "footer-key-foreground": VGA_TO_KLEVIX[11][0],
    },
)


def on_linux_console() -> bool:
    return os.environ.get("TERM") == "linux"


def console_palette() -> str:
    """Escape sequences that make the Linux console show the Klevix colours."""
    return "".join(f"\033]P{slot:x}{klevix[1:]}" for slot, (_, klevix) in VGA_TO_KLEVIX.items())


def use_console_glyphs() -> None:
    """Draw check boxes and radio buttons with characters every console font has."""
    from textual.widgets import Checkbox, RadioButton

    Checkbox.BUTTON_LEFT, Checkbox.BUTTON_INNER, Checkbox.BUTTON_RIGHT = "[", "x", "]"
    RadioButton.BUTTON_LEFT, RadioButton.BUTTON_INNER, RadioButton.BUTTON_RIGHT = "(", "*", ")"
