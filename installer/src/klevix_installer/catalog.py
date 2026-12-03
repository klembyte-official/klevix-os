# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Choices offered by the installer: languages, keyboards, apps."""

from __future__ import annotations

from pathlib import Path

# (locale, name shown in that language, default time zone)
LANGUAGES = [
    ("en_US.UTF-8", "English (United States)", "America/New_York"),
    ("en_GB.UTF-8", "English (United Kingdom)", "Europe/London"),
    ("nl_NL.UTF-8", "Nederlands", "Europe/Amsterdam"),
    ("nl_BE.UTF-8", "Nederlands (België)", "Europe/Brussels"),
    ("de_DE.UTF-8", "Deutsch", "Europe/Berlin"),
    ("fr_FR.UTF-8", "Français", "Europe/Paris"),
    ("es_ES.UTF-8", "Español", "Europe/Madrid"),
    ("it_IT.UTF-8", "Italiano", "Europe/Rome"),
    ("pt_PT.UTF-8", "Português", "Europe/Lisbon"),
    ("pt_BR.UTF-8", "Português (Brasil)", "America/Sao_Paulo"),
    ("pl_PL.UTF-8", "Polski", "Europe/Warsaw"),
    ("sv_SE.UTF-8", "Svenska", "Europe/Stockholm"),
    ("da_DK.UTF-8", "Dansk", "Europe/Copenhagen"),
    ("nb_NO.UTF-8", "Norsk bokmål", "Europe/Oslo"),
    ("fi_FI.UTF-8", "Suomi", "Europe/Helsinki"),
    ("tr_TR.UTF-8", "Türkçe", "Europe/Istanbul"),
]

# (XKB layout, XKB variant, label). US-International is the Klevix default.
KEYBOARDS = [
    ("us", "intl", "English (US, international with dead keys)"),
    ("us", "altgr-intl", "English (US, international with AltGr dead keys)"),
    ("us", "", "English (US)"),
    ("gb", "", "English (UK)"),
    ("nl", "", "Dutch"),
    ("be", "", "Belgian"),
    ("de", "", "German"),
    ("ch", "", "Swiss German"),
    ("fr", "", "French"),
    ("es", "", "Spanish"),
    ("it", "", "Italian"),
    ("pt", "", "Portuguese"),
    ("br", "", "Portuguese (Brazil)"),
    ("pl", "", "Polish"),
    ("se", "", "Swedish"),
    ("dk", "", "Danish"),
    ("no", "", "Norwegian"),
    ("fi", "", "Finnish"),
    ("tr", "", "Turkish"),
]

BROWSER_LABELS = {
    "firefox": "Firefox",
    "brave": "Brave",
    "chromium": "Chromium",
    "none": "No browser",
}

# Debian packages per choice. Brave comes from Brave's own apt repository.
BROWSER_PACKAGES = {
    "firefox": ["firefox-esr"],
    "chromium": ["chromium"],
    "brave": ["brave-browser"],
    "none": [],
}

BUNDLE_LABELS = {
    "minimal": "Minimal: just the system",
    "basic": "Basic: media player and office suite",
}
BUNDLE_PACKAGES = {
    "minimal": [],
    "basic": ["mpv", "libreoffice-writer", "libreoffice-calc", "libreoffice-impress"],
}

BRAVE_KEY_URL = "https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg"
BRAVE_SOURCE = (
    "Types: deb\n"
    "URIs: https://brave-browser-apt-release.s3.brave.com/\n"
    "Suites: stable\n"
    "Components: main\n"
    "Architectures: amd64\n"
    "Signed-By: /usr/share/keyrings/brave-browser-archive-keyring.gpg\n"
)


REGIONS = (
    "Africa",
    "America",
    "Antarctica",
    "Arctic",
    "Asia",
    "Atlantic",
    "Australia",
    "Europe",
    "Indian",
    "Pacific",
)


def timezones(root: Path = Path("/usr/share/zoneinfo")) -> list[str]:
    """Every Region/City zone, aliases included (Europe/Amsterdam is an alias of
    Europe/Brussels in the tz database, but people look for their own city)."""
    names = {"Etc/UTC"}
    for region in REGIONS:
        base = root / region
        if not base.is_dir():
            continue
        for path in base.rglob("*"):
            if path.is_file():
                names.add(path.relative_to(root).as_posix())
    if len(names) == 1:
        names |= {tz for _, _, tz in LANGUAGES}
    return sorted(names)


def default_timezone(locale: str) -> str:
    for loc, _, tz in LANGUAGES:
        if loc == locale:
            return tz
    return "Etc/UTC"
