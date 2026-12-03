# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""The install log: a file (F2 shows it) plus optional listeners."""

from __future__ import annotations

import threading
import time
from collections.abc import Callable
from pathlib import Path

DEFAULT_PATH = "/var/log/klevix-installer.log"


class InstallLog:
    def __init__(self, path: str | None = DEFAULT_PATH):
        self.path = path
        self.lines: list[str] = []
        self.listeners: list[Callable[[str], None]] = []
        self._lock = threading.Lock()
        if path:
            try:
                Path(path).parent.mkdir(parents=True, exist_ok=True)
                Path(path).touch(mode=0o600)
            except OSError:
                self.path = None

    def __call__(self, line: str) -> None:
        stamped = f"{time.strftime('%H:%M:%S')} {line}"
        with self._lock:
            self.lines.append(stamped)
            if self.path:
                with open(self.path, "a", encoding="utf-8") as fh:
                    fh.write(stamped + "\n")
        for listener in list(self.listeners):
            listener(stamped)
