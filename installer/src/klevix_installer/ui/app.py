# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""The interactive installer."""

from __future__ import annotations

import os
import subprocess
import threading

from textual.app import App
from textual.binding import Binding

from ..hardware import Machine, probe
from ..log import InstallLog
from ..model import InstallConfig
from . import theme

CSS = """
Screen {
    background: $background;
    color: $foreground;
}

#topbar {
    height: 1;
    dock: top;
    background: $surface;
    padding: 0 2;
}
#topbar .brand { width: auto; text-style: bold; }
#topbar .steps { width: 1fr; content-align: right middle; color: $muted; }

.page {
    padding: 1 4;
    height: 1fr;
}
.title {
    text-style: bold;
    color: $foreground;
    margin-bottom: 1;
}
.intro { color: $muted; margin-bottom: 1; }
.section { color: $primary; text-style: bold; margin-top: 1; }
.hint { color: $muted; }
.error { color: $error; height: auto; }
.field-label { margin-top: 1; color: $foreground; }

Input {
    border: tall $line;
    background: $surface;
    width: 60;
}
Input:focus { border: tall $primary; }
Select { width: 60; height: auto; border: none; background: transparent; }
SelectCurrent { border: tall $line; background: $surface; }
Select:focus > SelectCurrent { border: tall $primary; }
SelectOverlay { border: tall $primary; background: $surface; }
.row { height: auto; margin-top: 1; }
.page Vertical { height: auto; }

Checkbox, RadioButton {
    background: transparent;
    border: none;
    padding: 0;
}
Checkbox:focus, RadioButton:focus { text-style: bold; }
RadioSet { border: none; background: transparent; padding: 0; }
RadioSet:focus { border: none; }
Checkbox > .toggle--button, RadioButton > .toggle--button { background: $surface; color: $surface; }
Checkbox.-on > .toggle--button, RadioButton.-on > .toggle--button { color: $primary; }

.buttons {
    dock: bottom;
    height: 3;
    padding: 0 4;
    background: $background;
    align: left middle;
}
Button {
    border: none;
    height: 1;
    min-width: 12;
    margin-right: 2;
    background: $surface;
    color: $foreground;
    text-style: none;
}
Button:focus { background: $line; text-style: bold; }
Button.-primary { background: $primary; color: $background; text-style: bold; }
Button.-primary:focus { background: $secondary; }
Button:disabled { color: $muted; background: $surface; }

ListView, OptionList { background: $surface; border: none; height: auto; max-height: 10; width: 72; }
OptionList:focus { border: none; }

/* Always show where the keyboard is: the highlighted option, also when the
   list is not focused, and the example text dimmer than real values. */
OptionList > .option-list--option-highlighted { background: $line; color: $foreground; }
OptionList:focus > .option-list--option-highlighted { background: $primary; color: $background; text-style: bold; }
RadioSet > RadioButton.-selected { background: transparent; }
RadioSet:focus > RadioButton.-selected { background: $line; }
RadioSet:focus > RadioButton.-selected > .toggle--label { text-style: bold; }
Checkbox:focus { background: $line; }
Input > .input--placeholder { color: $line; }
Button.-error { background: $error; color: $background; text-style: bold; }
Button.-error:focus { background: $error; color: $foreground; text-style: bold reverse; }

.keys {
    dock: bottom;
    height: 1;
    padding: 0 4;
    color: $muted;
    background: $background;
}

ProgressBar { width: 72; margin: 1 0; }
Bar > .bar--bar { color: $primary; background: $surface; }
Bar > .bar--complete { color: $success; }
ProgressBar PercentageStatus { color: $foreground; }

RichLog { background: $surface; border: none; height: 1fr; }

Footer { background: $surface; }
"""


class InstallerApp(App):
    TITLE = "Klevix installer"
    ENABLE_COMMAND_PALETTE = False
    CSS = CSS
    BINDINGS = [
        Binding("f2", "show_log", "Install log", priority=True),
        Binding("f3", "shell", "Shell", priority=True),
        Binding("escape", "back", "Back"),
    ]

    def __init__(
        self,
        log: InstallLog,
        dry_run: bool = False,
        preset: InstallConfig | None = None,
        machine: Machine | None = None,
        console: bool | None = None,
    ):
        console = theme.on_linux_console() if console is None else console
        if console:
            theme.use_console_glyphs()
            # The console font has the light box-drawing lines but not the
            # half blocks of Textual's "tall" borders.
            type(self).CSS = CSS.replace("tall", "solid")
        else:
            type(self).CSS = CSS
        super().__init__()
        self.install_log = log
        self.dry_run = dry_run
        self.cfg = preset or InstallConfig()
        self.machine = machine
        self.online = False
        self.installing = False
        self.register_theme(theme.KLEVIX)
        self.register_theme(theme.KLEVIX_VT)
        self.theme = "klevix-vt" if console else "klevix"

    def on_mount(self) -> None:
        from .screens import STEPS, LanguageScreen

        if self.machine is None:
            try:
                self.machine = probe()
            except (OSError, subprocess.SubprocessError) as exc:
                if not self.dry_run:
                    raise
                from ..hardware import demo_machine

                self.install_log(f"hardware probe failed ({exc}); using a demo machine")
                self.machine = demo_machine()
        if self.cfg.options.lite is False and self.machine.low_memory:
            self.cfg.options.lite = True
        self.install_log(f"machine: firmware={self.machine.firmware} ram={self.machine.ram_bytes} "
                         f"disks={[d.path for d in self.machine.disks]} nvidia={self.machine.nvidia}")  # fmt: skip
        self.steps = STEPS
        self.push_screen(LanguageScreen())

    def ui_call(self, fn, *args) -> None:
        """Run fn on the UI thread, from the UI thread or a worker thread."""
        if threading.get_ident() == self._thread_id:
            fn(*args)
        else:
            self.call_from_thread(fn, *args)

    def action_back(self) -> None:
        if self.installing or len(self.screen_stack) <= 2:
            return
        self.pop_screen()

    def action_show_log(self) -> None:
        from .screens import LogScreen

        if not isinstance(self.screen, LogScreen):
            self.push_screen(LogScreen())

    def action_shell(self) -> None:
        if self.dry_run and os.name != "posix":
            self.notify("No shell in a dry run on this system.")
            return
        with self.suspend():
            print("\nKlevix installer shell. Type 'exit' to return to the installer.\n", flush=True)
            subprocess.run(["/bin/bash", "--login"], check=False)
