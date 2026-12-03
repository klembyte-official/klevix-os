# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Start the graphical installer (Qt Quick), normally full screen under cage."""

from __future__ import annotations

import os
import sys
from pathlib import Path

from ..hardware import Machine, demo_machine, probe
from ..log import InstallLog
from ..model import InstallConfig

HERE = Path(__file__).resolve().parent
LOGO_CANDIDATES = (
    Path("/usr/share/klevix/branding/klevix-logo-horizontal-on-dark.svg"),
    HERE.parents[3] / "desktop/branding/svg/klevix-logo-horizontal-on-dark.svg",  # source tree
)


def run(
    log: InstallLog,
    dry_run: bool = False,
    preset: InstallConfig | None = None,
    machine: Machine | None = None,
    screenshot_dir: Path | None = None,
    start_step: int = 0,
) -> int:
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    from PySide6.QtCore import QTimer, QUrl
    from PySide6.QtGui import QFontDatabase, QGuiApplication
    from PySide6.QtQml import QQmlApplicationEngine

    from .backend import Backend

    app = QGuiApplication(sys.argv)
    app.setApplicationName("Klevix installer")
    for font in Path(HERE).glob("fonts/*.ttf"):
        QFontDatabase.addApplicationFont(str(font))

    if machine is None:
        try:
            machine = probe()
        except OSError:
            if not dry_run:
                raise
            machine = demo_machine()
    backend = Backend(preset or InstallConfig(), machine, log, dry_run)

    engine = QQmlApplicationEngine()
    ctx = engine.rootContext()
    ctx.setContextProperty("installer", backend)
    ctx.setContextProperty("startStep", start_step)
    logo = next((p for p in LOGO_CANDIDATES if p.exists()), None)
    ctx.setContextProperty("logoUrl", QUrl.fromLocalFile(str(logo)) if logo else "")
    engine.load(QUrl.fromLocalFile(str(HERE / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 2
    window = engine.rootObjects()[0]
    if not dry_run or os.environ.get("KLEVIX_FULLSCREEN") == "1":
        window.showFullScreen()

    if screenshot_dir is not None:
        from PySide6.QtCore import QTimer

        screenshot_dir.mkdir(parents=True, exist_ok=True)
        target = screenshot_dir / f"step-{start_step + 1}.png"
        QTimer.singleShot(
            900, lambda: (window.screen().grabWindow(window.winId()).save(str(target)), app.quit())
        )
    return app.exec()
