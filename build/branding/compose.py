#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Place a logo from the logo library on a plain background and render a PNG.

The logo file is embedded unchanged (its own <svg> element nested inside a
canvas): logos are never redrawn or recoloured here.

    compose.py LOGO.svg OUT.png WIDTH HEIGHT [--logo-width FRACTION] [--background #0B0F1A]
               [--y FRACTION]
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

NIGHT = "#0B0F1A"


def nested_logo(svg_text: str, x: float, y: float, width: float, height: float) -> str:
    """Turn a logo file's root <svg> into a positioned, nested <svg>."""
    svg_text = re.sub(r"<\?xml[^>]*\?>", "", svg_text).strip()
    match = re.match(r"<svg\b([^>]*)>", svg_text)
    if not match:
        raise ValueError("not an SVG file")
    attrs = match.group(1)
    viewbox = re.search(r'viewBox="([^"]+)"', attrs)
    if not viewbox:
        raise ValueError("the logo has no viewBox")
    inner = svg_text[match.end() :]
    return (
        f'<svg x="{x:.2f}" y="{y:.2f}" width="{width:.2f}" height="{height:.2f}" '
        f'viewBox="{viewbox.group(1)}" preserveAspectRatio="xMidYMid meet">{inner}'
    )


def compose(logo: Path, width: int, height: int, logo_width: float, background: str, y_center: float) -> str:
    text = logo.read_text()
    vb = [float(v) for v in re.search(r'viewBox="([^"]+)"', text).group(1).split()]
    aspect = vb[3] / vb[2]
    w = width * logo_width
    h = w * aspect
    x = (width - w) / 2
    y = height * y_center - h / 2
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
        f'viewBox="0 0 {width} {height}">'
        f'<rect width="100%" height="100%" fill="{background}"/>'
        f"{nested_logo(text, x, y, w, h)}</svg>"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logo", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("width", type=int)
    parser.add_argument("height", type=int)
    parser.add_argument("--logo-width", type=float, default=0.3, help="logo width as a fraction of the canvas")
    parser.add_argument("--background", default=NIGHT)
    parser.add_argument("--y", type=float, default=0.5, help="vertical centre of the logo, as a fraction")
    args = parser.parse_args()

    svg = compose(args.logo, args.width, args.height, args.logo_width, args.background, args.y)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as tmp:
        tmp.write(svg)
    subprocess.run(["rsvg-convert", "-o", str(args.out), tmp.name], check=True)
    Path(tmp.name).unlink()
    return 0


if __name__ == "__main__":
    sys.exit(main())
