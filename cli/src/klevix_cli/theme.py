# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""klevix theme: dark or light, the accent colour, and lite mode.

Colours apply to your own desktop at once; lite mode applies to every user
from the next sign-in.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
from pathlib import Path

from .common import EXIT_OK, Failure, Output

LITE_FLAG = Path("/etc/klevix/lite")
SCHEMES = {"dark": "KlevixDark", "light": "KlevixLight"}
SPARK = "#FF7A2F"


def _tool(name: str) -> str:
    path = shutil.which(name)
    if not path:
        raise Failure("the desktop is not installed (" + name + " is missing)")
    return path


def _accent_rgb(value: str) -> str:
    value = SPARK if value == "default" else value
    if not re.fullmatch(r"#?[0-9a-fA-F]{6}", value):
        raise Failure("give the accent colour as #RRGGBB, for example #FF7A2F, or 'default'")
    value = value.lstrip("#")
    return ",".join(str(int(value[i : i + 2], 16)) for i in (0, 2, 4))


def command(args, out: Output) -> int:
    changed = False
    if args.mode:
        if os.geteuid() == 0:
            raise Failure("run this as your own user: colours belong to your desktop")
        subprocess.run(
            [_tool("plasma-apply-colorscheme"), SCHEMES[args.mode]], check=True, capture_output=True
        )
        out.event("done", f"{args.mode.capitalize()} mode.", mode=args.mode)
        changed = True
    if args.accent:
        if os.geteuid() == 0:
            raise Failure("run this as your own user: colours belong to your desktop")
        write = _tool("kwriteconfig6")
        subprocess.run([write, "--file", "kdeglobals", "--group", "General", "--key", "AccentColor",
                        _accent_rgb(args.accent)], check=True)  # fmt: skip
        subprocess.run([write, "--file", "kdeglobals", "--group", "General", "--key", "accentColorFromWallpaper",
                        "false"], check=True)  # fmt: skip
        # Re-apply the scheme so running apps pick up the new accent.
        current = "dark" if "Dark" in subprocess.run(
            ["kreadconfig6", "--file", "kdeglobals", "--group", "General", "--key", "ColorScheme"],
            capture_output=True, text=True).stdout else "light"  # fmt: skip
        subprocess.run([_tool("plasma-apply-colorscheme"), SCHEMES[current]], capture_output=True)
        out.event("done", f"Accent colour {args.accent}.", accent=args.accent)
        changed = True
    if args.lite:
        cmd = ["touch", str(LITE_FLAG)] if args.lite == "on" else ["rm", "-f", str(LITE_FLAG)]
        if os.geteuid() != 0:
            cmd = ["sudo", *cmd]
        if args.lite == "on":
            subprocess.run(["sudo", "mkdir", "-p", str(LITE_FLAG.parent)] if os.geteuid() else
                           ["mkdir", "-p", str(LITE_FLAG.parent)], check=True)  # fmt: skip
        if subprocess.run(cmd).returncode != 0:
            raise Failure("could not change lite mode")
        out.event(
            "done", f"Lite mode {args.lite}. It takes effect when you sign in again.", lite=args.lite == "on"
        )
        changed = True
    if not changed:
        out.event(
            "theme",
            f"Lite mode is {'on' if LITE_FLAG.exists() else 'off'}. "
            "Change with: klevix theme --dark | --light | --accent #RRGGBB | --lite on|off",
            lite=LITE_FLAG.exists(),
        )
    return EXIT_OK
