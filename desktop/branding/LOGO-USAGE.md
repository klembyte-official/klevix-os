# Klevix

Klevix is Klembyte's Linux distro: Windows-familiar, faster and lighter. This system holds its logo library, the colours and type the logo is built from, and the rules for using them. Use it for the OS itself (boot splash, login, start menu, installer, Klevix Center), the website at klevix.klembyte.com and anything that carries the name.

## The logo: Spark

The mark is an **x with a spark**: one full stroke, one shorter faded stroke (55% of the brand orange) and a dot at the top right. It reads as the x that ends the name, as forward motion, and as the spark of something starting up.

The wordmark is **klevix**, always lowercase, set in Space Grotesk SemiBold with -0.03em tracking, outlined to shapes in every file. The final **x** is always in the brand orange; the other letters are in `ink`.

| Version | Use it for | Files (Logos, Marks) |
| --- | --- | --- |
| Horizontal logo | Default. Website header, installer, docs, slides | `klevix-logo-horizontal-on-dark.svg`, `-on-light.svg` |
| Stacked logo | Square spaces: login screen, about box, social avatars with room | `klevix-logo-stacked-on-dark.svg`, `-on-light.svg` |
| Wordmark only | Where the mark already shows nearby (a window title with the app icon) | `klevix-wordmark-on-dark.svg`, `-on-light.svg` |
| Mark only | Small spaces, favicons, taskbar, boot splash | `klevix-mark.svg` (dark grounds), `klevix-mark-ember.svg` (light grounds) |
| One-colour | Print, engraving, overlays on photos | `*-white.svg`, `*-black.svg` (solid, no faded stroke) |
| App icon | Start menu, taskbar, store, favicon | `klevix-appicon.svg` (night tile), `-light.svg`, `-orange.svg`; PNG 16–1024 |

### Colour per ground

- On `night` or any dark ground: mark and x in `spark-orange`, other letters `white`.
- On `mist`, `white` or any light ground: mark and x in `ember`, other letters `night`. Spark orange is too light there (2.6:1).
- On photos or busy grounds: the white or black one-colour version only.

### Clear space and minimum size

- Keep clear space on every side equal to the **height of the letter x** in the wordmark. For the mark alone: a quarter of the mark's width.
- Horizontal logo: at least **96 px** wide on screen, 25 mm in print.
- Mark: at least **16 px**. Below 24 px use the app icon PNG made for that size (16, 24, 32) rather than scaling the SVG.

### Don't

- Don't recolour the mark or the wordmark outside the tokens below, and never colour more than the x.
- Don't stretch, rotate, outline or add shadows or glows.
- Don't retype the wordmark in a font; use the outlined files.
- Don't put the full-colour logo on mid-tone or busy grounds.
- Don't rebuild the mark from the app icon or change the faded stroke's opacity.

## Animation

| File | What | Use |
| --- | --- | --- |
| `klevix-intro-on-dark.svg` / `-on-light.svg` | 1.5 s reveal, plays once: main stroke draws, faded stroke follows, the dot pops with a ripple, letters rise in | Website hero, installer start, welcome app |
| `klevix-intro-*.gif` / `.mp4` | The same, rendered (GIF 640 px, MP4 1280 px, 60 fps) | Social posts, Discord, videos |
| `klevix-loader.svg` / `-ember.svg` | 1.6 s seamless loop: strokes draw and erase, the dot pulses | Loading states, splash while apps start |
| `klevix-loader-on-dark.gif` / `.mp4` | The loop, rendered | Previews, Discord |
| Plymouth theme (in the download) | The loader as 40 frames at 25 fps on `night` | Boot splash |

Motion rules: ease-out curves (fast start, soft landing), no bounce beyond the dot's single 1.2× overshoot, total intro at most 1.5 s. Respect reduced-motion settings: show the static logo instead.

## Colour

`spark-orange` and `night` are the identity. `ember` exists only so the orange stays legible on light grounds. Dark is the default theme, matching the OS.

## Type

- **Space Grotesk** (display): the wordmark's face; use it for big headings and marketing only.
- **Inter** (UI): everything in the OS interface, set from the `UI` styles.

Both are under the SIL Open Font License; the font files are in this system.
