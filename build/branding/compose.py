#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Place a logo from the logo library on a background and render a PNG.

The logo file is embedded unchanged (its own <svg> element nested inside a
canvas): logos are never redrawn or recoloured here. The background is plain
by default; the optional light effects are pure SVG gradients behind the logo:

    --glow ALPHA      a large, soft Ember glow centred a little below the logo
    --vignette ALPHA  darker (on light backgrounds: cooler) corners
    --rays ALPHA      a faint diagonal band of light across the canvas
    --grain ALPHA     fine noise that hides gradient banding on 8-bit screens

    compose.py LOGO.svg OUT.png WIDTH HEIGHT [--logo-width FRACTION] [--background #0B0F1A]
               [--y FRACTION] [--glow ALPHA] [--vignette ALPHA] [--rays ALPHA] [--grain ALPHA]
               [--no-logo]
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

NIGHT = "#0B0F1A"
SPARK = "#FF7A2F"
EMBER = "#E2581A"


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


def is_light(colour: str) -> bool:
    """True for a light #RRGGBB background (luminance above one half)."""
    value = colour.lstrip("#")
    if len(value) != 6:
        return False
    r, g, b = (int(value[i : i + 2], 16) / 255 for i in (0, 2, 4))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.5


def stops(colour_stops: list[tuple[float, str, float]]) -> str:
    return "".join(
        f'<stop offset="{offset:.3f}" stop-color="{colour}" stop-opacity="{opacity:.4f}"/>'
        for offset, colour, opacity in colour_stops
    )


def ellipse(name: str, cx: float, cy: float, r: float, sx: float, sy: float, colour_stops) -> str:
    """A radial gradient stretched to an ellipse (sx, sy) around its centre."""
    return (
        f'<radialGradient id="{name}" gradientUnits="userSpaceOnUse" cx="{cx:.1f}" cy="{cy:.1f}" '
        f'r="{r:.1f}" gradientTransform="translate({cx:.1f} {cy:.1f}) scale({sx} {sy}) '
        f'translate({-cx:.1f} {-cy:.1f})">{stops(colour_stops)}</radialGradient>'
    )


def effects(
    width: int, height: int, cx: float, cy: float, light: bool, glow: float, vignette: float, rays: float
) -> tuple[str, str]:
    """Gradient definitions and the shapes that use them, drawn under the logo."""
    defs: list[str] = []
    shapes: list[str] = []
    diagonal = (width**2 + height**2) ** 0.5
    if glow > 0:
        # Cool depth first: the top of the canvas a shade lighter and bluer than
        # Night, so the warm light below has something to stand against.
        sky = "#22305A" if not light else "#FFFFFF"
        defs.append(
            ellipse("sky", width / 2, -height * 0.1, diagonal * 0.6, 1.3, 0.75,
                    [(0.0, sky, glow * 1.1), (0.5, sky, glow * 0.35), (1.0, sky, 0.0)])
        )  # fmt: skip
        shapes.append(f'<rect width="{width}" height="{height}" fill="url(#sky)"/>')
        # Wide and soft: a flattened halo that fades out well before the edges,
        # Spark at the heart and Ember at the rim, so it reads as light.
        defs.append(
            ellipse("glow", cx, cy, diagonal * 0.36, 1.55, 0.62,
                    [(0.0, SPARK, glow), (0.12, SPARK, glow * 0.72), (0.30, EMBER, glow * 0.34),
                     (0.55, EMBER, glow * 0.10), (0.80, EMBER, glow * 0.025), (1.0, EMBER, 0.0)])
        )  # fmt: skip
        shapes.append(f'<rect width="{width}" height="{height}" fill="url(#glow)"/>')
        # A thin, bright horizon under the wordmark, where the light comes from.
        hy = cy + height * 0.075
        defs.append(
            ellipse("horizon", cx, hy, width * 0.42, 1.0, 0.04,
                    [(0.0, SPARK, min(1.0, glow * 1.6)), (0.35, SPARK, glow * 0.6),
                     (0.7, EMBER, glow * 0.15), (1.0, EMBER, 0.0)])
        )  # fmt: skip
        shapes.append(f'<rect width="{width}" height="{height}" fill="url(#horizon)"/>')
    if rays > 0:
        # A faint band of light falling from the top left across the logo.
        tint = "#FFFFFF" if not light else SPARK
        defs.append(
            f'<linearGradient id="rays" gradientUnits="userSpaceOnUse" x1="0" y1="0" '
            f'x2="{width:.1f}" y2="{height * 1.6:.1f}">'
            + stops(
                [
                    (0.0, tint, 0.0),
                    (0.26, tint, 0.0),
                    (0.38, tint, rays),
                    (0.43, tint, rays * 0.45),
                    (0.50, tint, rays * 0.8),
                    (0.66, tint, 0.0),
                    (1.0, tint, 0.0),
                ]
            )
            + "</linearGradient>"
        )
        shapes.append(f'<rect width="{width}" height="{height}" fill="url(#rays)"/>')
    if vignette > 0:
        shade = "#000000" if not light else "#7D879C"
        defs.append(
            f'<radialGradient id="vignette" gradientUnits="userSpaceOnUse" cx="{width / 2:.1f}" '
            f'cy="{height * 0.46:.1f}" r="{diagonal * 0.54:.1f}">'
            + stops([(0.4, shade, 0.0), (0.78, shade, vignette * 0.5), (1.0, shade, vignette)])
            + "</radialGradient>"
        )
        shapes.append(f'<rect width="{width}" height="{height}" fill="url(#vignette)"/>')
    return "".join(defs), "".join(shapes)


def grain_layer(width: int, height: int, grain: float) -> tuple[str, str]:
    """Neutral noise at a low opacity over the gradients: dithering against banding."""
    if grain <= 0:
        return "", ""
    defs = (
        '<filter id="grain" x="0" y="0" width="100%" height="100%" color-interpolation-filters="sRGB">'
        '<feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="2" seed="7" stitchTiles="stitch"/>'
        '<feColorMatrix type="saturate" values="0"/>'
        "</filter>"
    )
    shape = f'<rect width="{width}" height="{height}" filter="url(#grain)" opacity="{grain:.4f}"/>'
    return defs, shape


def compose(
    logo: Path,
    width: int,
    height: int,
    logo_width: float,
    background: str,
    y_center: float,
    glow: float = 0.0,
    vignette: float = 0.0,
    rays: float = 0.0,
    grain: float = 0.0,
    show_logo: bool = True,
) -> str:
    text = logo.read_text()
    vb = [float(v) for v in re.search(r'viewBox="([^"]+)"', text).group(1).split()]
    aspect = vb[3] / vb[2]
    w = width * logo_width
    h = w * aspect
    x = (width - w) / 2
    y = height * y_center - h / 2
    light = is_light(background)
    # The glow sits a little below the logo's centre: lit from beneath, like a horizon.
    fx_defs, fx_shapes = effects(width, height, width / 2, y + h * 0.8, light, glow, vignette, rays)
    grain_defs, grain_shape = grain_layer(width, height, grain)
    defs = f"<defs>{fx_defs}{grain_defs}</defs>" if fx_defs or grain_defs else ""
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
        f'viewBox="0 0 {width} {height}">{defs}'
        f'<rect width="100%" height="100%" fill="{background}"/>'
        f"{fx_shapes}{grain_shape}"
        f"{nested_logo(text, x, y, w, h) if show_logo else ''}</svg>"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("logo", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("width", type=int)
    parser.add_argument("height", type=int)
    parser.add_argument("--logo-width", type=float, default=0.3, help="logo width as a fraction of the canvas")
    parser.add_argument("--background", default=NIGHT)
    parser.add_argument("--y", type=float, default=0.5, help="vertical centre of the logo, as a fraction")
    parser.add_argument("--glow", type=float, default=0.0, help="opacity of the Ember glow (0: none)")
    parser.add_argument("--vignette", type=float, default=0.0, help="opacity of the corner vignette (0: none)")
    parser.add_argument("--rays", type=float, default=0.0, help="opacity of the diagonal light (0: none)")
    parser.add_argument("--grain", type=float, default=0.0, help="opacity of the anti-banding grain (0: none)")
    parser.add_argument(
        "--no-logo",
        action="store_true",
        help="leave the logo out (the login screen draws it itself); the light stays where it would be",
    )
    args = parser.parse_args()

    svg = compose(
        args.logo,
        args.width,
        args.height,
        args.logo_width,
        args.background,
        args.y,
        glow=args.glow,
        vignette=args.vignette,
        rays=args.rays,
        grain=args.grain,
        show_logo=not args.no_logo,
    )
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as tmp:
        tmp.write(svg)
    subprocess.run(["rsvg-convert", "-o", str(args.out), tmp.name], check=True)
    Path(tmp.name).unlink()
    return 0


if __name__ == "__main__":
    sys.exit(main())
