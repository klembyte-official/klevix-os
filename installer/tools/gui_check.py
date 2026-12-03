#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Development check of the graphical installer: open the dropdowns, type into
them like a user, and save screenshots. Dry run with a demo machine.

    PYTHONPATH=src python3 tools/gui_check.py OUTPUT_DIR
"""

import sys
from pathlib import Path

from klevix_installer.gui.app import LOGO_CANDIDATES
from klevix_installer.gui.backend import Backend
from klevix_installer.hardware import demo_machine
from klevix_installer.log import InstallLog
from klevix_installer.model import InstallConfig
from PySide6.QtCore import Q_ARG, QEvent, QMetaObject, QObject, Qt, QTimer, QUrl
from PySide6.QtGui import QGuiApplication, QKeyEvent
from PySide6.QtQml import QQmlApplicationEngine

out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
app = QGuiApplication(sys.argv)
backend = Backend(InstallConfig(), demo_machine(), InstallLog(None), dry_run=True)
engine = QQmlApplicationEngine()
engine.rootContext().setContextProperty("installer", backend)
engine.rootContext().setContextProperty("startStep", 0)
logo = next(p for p in LOGO_CANDIDATES if p.exists())
engine.rootContext().setContextProperty("logoUrl", QUrl.fromLocalFile(str(logo)))
engine.load(QUrl.fromLocalFile(str(Path("src/klevix_installer/gui/qml/Main.qml").resolve())))
win = engine.rootObjects()[0]
results = []


def shot(name):
    QMetaObject.invokeMethod(win, "grabTo", Q_ARG("QVariant", str(out / f"{name}.png")))


def type_text(text):
    """Send key presses to the window like a keyboard does."""
    for ch in text:
        key = getattr(Qt.Key, f"Key_{ch.upper()}", Qt.Key.Key_unknown)
        for kind in (QEvent.Type.KeyPress, QEvent.Type.KeyRelease):
            QGuiApplication.sendEvent(win, QKeyEvent(kind, key, Qt.KeyboardModifier.NoModifier, ch))


def combo(name):
    return win.findChild(QObject, name)


steps = []


def step(fn, delay=500):
    steps.append((fn, delay))


def run_steps():
    if not steps:
        print("\n".join(results))
        app.quit()
        return
    fn, delay = steps.pop(0)
    fn()
    QTimer.singleShot(delay, run_steps)


# 1. Open the language list: it must show many entries, not one.
step(lambda: QMetaObject.invokeMethod(combo("language"), "openList"))
step(lambda: shot("a-language-open"))
step(lambda: QMetaObject.invokeMethod(combo("language"), "closeList"))
# 2. Type "amst" in the time zone field (closed): Europe/Amsterdam is chosen.
step(lambda: combo("timezone").forceActiveFocus())
step(lambda: type_text("amst"))
step(lambda: results.append("timezone after typing 'amst': " + combo("timezone").property("currentText")))
# 3. Open the time zone list: it opens at the chosen zone.
step(lambda: QMetaObject.invokeMethod(combo("timezone"), "openList"))
step(lambda: shot("b-timezone-open"))
step(lambda: QMetaObject.invokeMethod(combo("timezone"), "closeList"))
# 4. Language by typing: "ned" picks Nederlands.
step(lambda: combo("language").forceActiveFocus())
step(lambda: type_text("ned"))
step(lambda: results.append("language after typing 'ned': " + combo("language").property("currentText")))
step(lambda: shot("c-after-typing"), 300)

QTimer.singleShot(800, run_steps)
sys.exit(app.exec())
