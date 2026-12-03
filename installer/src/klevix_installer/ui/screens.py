# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Installer screens, in order: language, network, disk, account, options,
summary, then the install itself."""

from __future__ import annotations

import os
import re
import subprocess
from pathlib import Path

from textual import on, work
from textual.app import ComposeResult
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.screen import ModalScreen, Screen
from textual.widgets import (
    Button,
    Checkbox,
    Footer,
    Input,
    Label,
    OptionList,
    ProgressBar,
    RadioButton,
    RadioSet,
    RichLog,
    Select,
    Static,
)
from textual.widgets.option_list import Option

from .. import catalog, network, storage
from ..engine import Installer, InstallError
from ..hardware import is_online
from ..model import (
    ConfigError,
    Network,
    StaticAddress,
    Wifi,
    validate_account,
    validate_network,
    validate_passphrase,
)
from ..runner import Runner

BRAND = "klevi[$primary]x[/]"


class StepScreen(Screen):
    """A page of the installer: a title, its fields, Back and Continue."""

    title_text = ""
    intro_text = ""
    continue_label = "Continue"
    keys_text = "Tab next field   Shift+Tab previous   Enter confirm   Esc back"

    def compose(self) -> ComposeResult:
        steps = self.app.steps
        index = steps.index(type(self)) + 1 if type(self) in steps else len(steps)
        with Horizontal(id="topbar"):
            yield Static(BRAND, classes="brand", markup=True)
            yield Static(f"Step {index} of {len(steps)}  {self.title_text}", classes="steps")
        with VerticalScroll(classes="page"):
            yield Label(self.title_text, classes="title")
            if self.intro_text:
                yield Static(self.intro_text, classes="intro")
            yield from self.body()
            yield Static("", classes="error", id="error")
        yield Static(self.keys_text, classes="keys")
        with Horizontal(classes="buttons"):
            yield Button(self.continue_label, variant="primary", id="continue")
            if len(self.app.screen_stack) > 1:
                yield Button("Back", id="back")
        yield Footer()

    def body(self) -> ComposeResult:
        yield from ()

    def save(self) -> str | None:
        """Store the answers in app.cfg; return an error message or None."""
        return None

    def next_screen(self) -> Screen:
        steps = self.app.steps
        following = steps[steps.index(type(self)) + 1]
        return following()

    def show_error(self, message: str) -> None:
        self.query_one("#error", Static).update(message)

    @on(Button.Pressed, "#back")
    def go_back(self) -> None:
        self.app.action_back()

    @on(Button.Pressed, "#continue")
    def go_on(self) -> None:
        self.show_error("")
        try:
            error = self.save()
        except ConfigError as exc:
            error = str(exc)
        if error:
            self.show_error(error)
            return
        self.proceed()

    def proceed(self) -> None:
        self.app.push_screen(self.next_screen())

    @property
    def cfg(self):
        return self.app.cfg


# --- 1. Language and keyboard ------------------------------------------------------------


class LanguageScreen(StepScreen):
    keys_text = "Tab next field   Enter open a list   Type to search a list   Esc back"
    title_text = "Language and keyboard"
    intro_text = "Choose the language of your Klevix system and the layout of your keyboard."

    def body(self) -> ComposeResult:
        cfg = self.cfg
        yield Label("Language", classes="field-label")
        yield Select(
            [(name, loc) for loc, name, _ in catalog.LANGUAGES],
            value=cfg.locale if any(cfg.locale == loc for loc, _, _ in catalog.LANGUAGES) else "en_US.UTF-8",
            allow_blank=False,
            id="language",
        )
        yield Label("Keyboard layout", classes="field-label")
        current = f"{cfg.keyboard.layout}:{cfg.keyboard.variant}"
        options = [(label, f"{layout}:{variant}") for layout, variant, label in catalog.KEYBOARDS]
        yield Select(options, value=current if current in dict(map(reversed, options)) else "us:intl",
                     allow_blank=False, id="keyboard")  # fmt: skip
        yield Input(placeholder="Type here to test your keyboard", id="kbtest")
        yield Label("Time zone", classes="field-label")
        zones = catalog.timezones()
        tz = cfg.timezone if cfg.timezone in zones else "Etc/UTC"
        yield Select([(z.replace("_", " "), z) for z in zones], value=tz, allow_blank=False, id="timezone")
        self._tz_touched = cfg.timezone != "Etc/UTC"

    @on(Select.Changed, "#language")
    def language_changed(self, event: Select.Changed) -> None:
        if not self._tz_touched:
            tz = catalog.default_timezone(str(event.value))
            select = self.query_one("#timezone", Select)
            self._setting_tz = True
            select.value = tz

    @on(Select.Changed, "#timezone")
    def timezone_changed(self) -> None:
        if getattr(self, "_setting_tz", False):
            self._setting_tz = False
            return
        self._tz_touched = True

    @on(Select.Changed, "#keyboard")
    def keyboard_changed(self, event: Select.Changed) -> None:
        layout, variant = str(event.value).split(":")
        self.apply_console_keymap(layout, variant)

    @work(thread=True, exclusive=True, group="keymap")
    def apply_console_keymap(self, layout: str, variant: str) -> None:
        """Let the keyboard test field use the chosen layout (Linux console only)."""
        if self.app.dry_run or os.environ.get("TERM") != "linux":
            return
        text = Path("/etc/default/keyboard").read_text() if Path("/etc/default/keyboard").exists() else ""
        text = (
            re.sub(r"^XKBLAYOUT=.*$", f'XKBLAYOUT="{layout}"', text, flags=re.M) or f'XKBLAYOUT="{layout}"\n'
        )
        text = re.sub(r"^XKBVARIANT=.*$", f'XKBVARIANT="{variant}"', text, flags=re.M)
        if "XKBVARIANT=" not in text:
            text += f'XKBVARIANT="{variant}"\n'
        Path("/etc/default/keyboard").write_text(text)
        subprocess.run(["setupcon", "--force", "-k"], capture_output=True, check=False)

    def save(self) -> str | None:
        self.cfg.locale = str(self.query_one("#language", Select).value)
        layout, variant = str(self.query_one("#keyboard", Select).value).split(":")
        self.cfg.keyboard.layout, self.cfg.keyboard.variant = layout, variant
        self.cfg.timezone = str(self.query_one("#timezone", Select).value)
        return None


# --- 2. Network ---------------------------------------------------------------------------


class NetworkScreen(StepScreen):
    keys_text = "Tab next field   Up/Down choose   Space select   Enter confirm   Esc back"
    title_text = "Network"
    intro_text = (
        "Klevix installs without a network too. With one, the installer can add your browser, "
        "app bundle and drivers, and import SSH keys from GitHub."
    )

    def body(self) -> ComposeResult:
        yield Static(self.status_text(), id="netstatus")
        yield Label("Connection", classes="section")
        mode = self.cfg.network.mode
        with RadioSet(id="mode"):
            yield RadioButton("Automatic (DHCP)", value=mode == "dhcp", id="dhcp")
            yield RadioButton("Manual (static IP address)", value=mode == "static", id="static")
            yield RadioButton("No network: install offline", value=mode == "offline", id="offline")
        with Vertical(id="static-fields"):
            s = self.cfg.network.static
            interfaces = self.app.machine.interfaces or ["eth0"]
            yield Label("Network interface", classes="field-label")
            yield Select([(i, i) for i in interfaces], value=s.interface or interfaces[0], allow_blank=False,
                         id="iface")  # fmt: skip
            yield Label("Address with prefix", classes="field-label")
            yield Input(value=s.address, placeholder="for example 192.168.1.50/24", id="address")
            yield Label("Gateway", classes="field-label")
            yield Input(value=s.gateway, placeholder="for example 192.168.1.1", id="gateway")
            yield Label("DNS servers, separated by spaces", classes="field-label")
            yield Input(value=" ".join(s.dns), placeholder="for example 1.1.1.1 9.9.9.9", id="dns")
        if self.app.machine.wifi_interfaces:
            yield Label("Wifi (optional)", classes="section")
            yield Select([], prompt="Searching for networks...", id="ssid")
            yield Input(placeholder="Wifi password", password=True, id="wifipass")

    def on_mount(self) -> None:
        self.query_one("#static-fields").display = self.cfg.network.mode == "static"
        if self.app.machine.wifi_interfaces:
            self.scan()

    def status_text(self) -> str:
        if self.app.dry_run:
            return "[$success]Connected[/] (dry run)"
        addrs = network.addresses()
        if addrs:
            return "[$success]Connected:[/] " + ", ".join(addrs)
        return "[$muted]Not connected.[/]"

    @work(thread=True, exclusive=True, group="wifi")
    def scan(self) -> None:
        found = [] if self.app.dry_run else network.scan_wifi()
        options = [(f"{ssid}  ({signal}%{'' if sec else ', open'})", ssid) for ssid, signal, sec in found]

        def update() -> None:
            select = self.query_one("#ssid", Select)
            select.set_options(options)
            select.prompt = "Choose a network" if options else "No wifi networks found"

        self.app.call_from_thread(update)

    @on(RadioSet.Changed, "#mode")
    def mode_changed(self, event: RadioSet.Changed) -> None:
        self.query_one("#static-fields").display = event.pressed.id == "static"

    def save(self) -> str | None:
        pressed = self.query_one("#mode", RadioSet).pressed_button
        mode = pressed.id if pressed else "dhcp"
        net = Network(mode=mode)
        if mode == "static":
            net.static = StaticAddress(
                interface=str(self.query_one("#iface", Select).value),
                address=self.query_one("#address", Input).value.strip(),
                gateway=self.query_one("#gateway", Input).value.strip(),
                dns=self.query_one("#dns", Input).value.replace(",", " ").split(),
            )
        if self.app.machine.wifi_interfaces and mode != "offline":
            ssid = self.query_one("#ssid", Select).value
            if ssid and ssid != Select.BLANK:
                net.wifi = Wifi(ssid=str(ssid), password=self.query_one("#wifipass", Input).value)
        validate_network(net)
        self.cfg.network = net
        return None

    def proceed(self) -> None:
        self.query_one("#netstatus", Static).update("Connecting...")
        self.query_one("#continue", Button).disabled = True
        self.connect()

    @work(thread=True, exclusive=True, group="connect")
    def connect(self) -> None:
        net = self.cfg.network
        if net.mode != "offline" and not self.app.dry_run:
            network.apply(net, Runner(self.app.install_log))
        online = net.mode != "offline" and (self.app.dry_run or is_online())
        if net.mode != "offline" and not online and not self.app.dry_run:
            # DHCP may need a moment after a cable is plugged in.
            import time

            for _ in range(5):
                time.sleep(1)
                if is_online():
                    online = True
                    break

        def done() -> None:
            self.app.online = online
            self.query_one("#continue", Button).disabled = False
            self.query_one("#netstatus", Static).update(self.status_text())
            if net.mode != "offline" and not online:
                self.notify("No internet connection. The install continues offline.", severity="warning")
            self.app.push_screen(self.next_screen())

        self.app.call_from_thread(done)


# --- 3. Disk --------------------------------------------------------------------------------


class DiskScreen(StepScreen):
    keys_text = "Tab next field   Up/Down choose   Space select   Enter confirm   Esc back"
    title_text = "Disk"
    intro_text = "Klevix uses a whole disk. Everything on the disk you choose is erased."

    def body(self) -> ComposeResult:
        disks = self.app.machine.disks
        options = []
        for disk in disks:
            reason = disk.ineligible_reason()
            text = f"{disk.path:<16} {disk.description}"
            if disk.has_windows:
                text += "  [Windows found]"
            if reason:
                text += f"  ({reason})"
            options.append(Option(text, id=disk.path, disabled=bool(reason)))
        yield Label("Install to", classes="field-label")
        if not any(d.ineligible_reason() is None for d in disks):
            yield Static("[$error]No disk can hold Klevix. It needs at least 25 GB.[/]")
        yield OptionList(*options, id="disks")
        with Horizontal(classes="row"):
            yield Button("Install next to Windows (beta)", disabled=True, id="dualboot")
            yield Button("Advanced (beta)", disabled=True, id="advanced")
        yield Label("Encryption", classes="section")
        enc = self.cfg.disk.encryption
        yield Checkbox("Encrypt the disk (recommended)", value=enc.enabled, id="encrypt")
        with Vertical(id="passfields"):
            yield Static("You enter this passphrase every time Klevix starts. If you lose it, your files are lost.",
                         classes="hint")  # fmt: skip
            yield Input(placeholder="Passphrase (at least 8 characters)", password=True, id="pass1")
            yield Input(placeholder="Repeat the passphrase", password=True, id="pass2")

    def on_mount(self) -> None:
        options = self.query_one("#disks", OptionList)
        current = self.cfg.disk.device
        for index in range(options.option_count):
            option = options.get_option_at_index(index)
            if not option.disabled and (not current or option.id == current):
                options.highlighted = index
                break
        self.query_one("#passfields").display = self.cfg.disk.encryption.enabled

    @on(Checkbox.Changed, "#encrypt")
    def encrypt_changed(self, event: Checkbox.Changed) -> None:
        self.query_one("#passfields").display = event.value

    def selected_disk(self) -> storage.Disk | None:
        options = self.query_one("#disks", OptionList)
        if options.highlighted is None:
            return None
        option = options.get_option_at_index(options.highlighted)
        if option.disabled:
            return None
        return next(d for d in self.app.machine.disks if d.path == option.id)

    def save(self) -> str | None:
        disk = self.selected_disk()
        if disk is None:
            return "Choose a disk."
        encrypt = self.query_one("#encrypt", Checkbox).value
        passphrase = self.query_one("#pass1", Input).value
        if encrypt:
            validate_passphrase(passphrase)
            if passphrase != self.query_one("#pass2", Input).value:
                return "The passphrases do not match."
        self.cfg.disk.device = disk.path
        self.cfg.disk.strategy = "whole-disk"
        self.cfg.disk.encryption.enabled = encrypt
        self.cfg.disk.encryption.passphrase = passphrase if encrypt else ""
        return None

    def proceed(self) -> None:
        disk = self.selected_disk()
        assert disk is not None

        def answer(confirmed: bool | None) -> None:
            if confirmed:
                self.app.push_screen(self.next_screen())

        self.app.push_screen(EraseConfirm(disk), answer)


class EraseConfirm(ModalScreen[bool]):
    DEFAULT_CSS = """
    EraseConfirm { align: center middle; background: $background 60%; }
    EraseConfirm > Vertical { width: 70; height: auto; padding: 1 2; background: $surface; border: tall $error; }
    EraseConfirm .buttons { dock: none; padding: 0; margin-top: 1; background: $surface; }
    """

    def __init__(self, disk: storage.Disk):
        super().__init__()
        self.disk = disk

    def compose(self) -> ComposeResult:
        with Vertical():
            yield Label("[b]This erases the whole disk[/b]", markup=True)
            yield Static(
                f"\nEverything on [b]{self.disk.path}[/b], {self.disk.description}, is deleted"
                + (", including Windows" if self.disk.has_windows else "")
                + ". This cannot be undone.\n\nThe disk is only changed once you start the install on the last page."
            )
            with Horizontal(classes="buttons"):
                yield Button("Back", id="no")
                yield Button("Use this disk", variant="error", id="yes")

    def on_mount(self) -> None:
        self.query_one("#no", Button).focus()

    @on(Button.Pressed)
    def pressed(self, event: Button.Pressed) -> None:
        self.dismiss(event.button.id == "yes")


# --- 4. Account -----------------------------------------------------------------------------


class AccountScreen(StepScreen):
    title_text = "Your account"
    intro_text = "This account can install software and change the system."

    def body(self) -> ComposeResult:
        acc = self.cfg.account
        yield Label("Your name", classes="field-label")
        yield Input(value=acc.full_name, placeholder="for example Alex Jansen", id="fullname")
        yield Label("User name", classes="field-label")
        yield Input(value=acc.username, placeholder="for example alex", id="username")
        yield Label("Password", classes="field-label")
        yield Input(password=True, placeholder="At least 6 characters", id="pw1")
        yield Input(password=True, placeholder="Repeat the password", id="pw2")
        yield Label("Computer name", classes="field-label")
        yield Input(value=acc.hostname, id="hostname")
        yield Label("SSH (remote access)", classes="section")
        yield Static("SSH is on, accepts keys only (no passwords) and only from your local network.",
                     classes="hint")  # fmt: skip
        ssh = self.cfg.ssh
        yield Input(value=ssh.authorized_keys[0] if ssh.authorized_keys else "",
                    placeholder="Optional: paste a public key (ssh-ed25519 AAAA...)", id="sshkey")  # fmt: skip
        yield Input(value=" ".join(ssh.github_users), placeholder="Optional: import keys from a GitHub user name",
                    id="github")  # fmt: skip
        self._username_touched = bool(acc.username)

    @on(Input.Changed, "#fullname")
    def name_changed(self, event: Input.Changed) -> None:
        if self._username_touched:
            return
        first = event.value.strip().split(" ")[0].lower() if event.value.strip() else ""
        suggestion = re.sub(r"[^a-z0-9_-]", "", first)
        field = self.query_one("#username", Input)
        self._auto_username = suggestion
        field.value = suggestion

    @on(Input.Changed, "#username")
    def username_changed(self, event: Input.Changed) -> None:
        if event.value != getattr(self, "_auto_username", None):
            self._username_touched = True

    def save(self) -> str | None:
        acc = self.cfg.account
        acc.full_name = self.query_one("#fullname", Input).value.strip()
        acc.username = self.query_one("#username", Input).value.strip()
        acc.password = self.query_one("#pw1", Input).value
        acc.hostname = self.query_one("#hostname", Input).value.strip().lower()
        if acc.password != self.query_one("#pw2", Input).value:
            return "The passwords do not match."
        validate_account(acc)
        key = self.query_one("#sshkey", Input).value.strip()
        if key and not key.startswith(("ssh-", "ecdsa-", "sk-")):
            return "That does not look like a public SSH key. It starts with ssh-ed25519, ssh-rsa or ecdsa-."
        self.cfg.ssh.authorized_keys = [key] if key else []
        self.cfg.ssh.github_users = self.query_one("#github", Input).value.split()
        if self.cfg.ssh.github_users and not self.app.online:
            return "Importing keys from GitHub needs a network. Go back to Network, or paste the key instead."
        return None


# --- 5. Options -----------------------------------------------------------------------------


class OptionsScreen(StepScreen):
    keys_text = "Tab next field   Up/Down choose   Space select   Enter confirm   Esc back"
    title_text = "Options"

    def body(self) -> ComposeResult:
        opt, machine, online = self.cfg.options, self.app.machine, self.app.online
        yield Label("Performance", classes="section")
        yield Checkbox("Lite mode: no blur or animations", value=opt.lite, id="lite")
        hint = "Recommended for this computer (4 GB of memory or less)." if machine.low_memory else \
            "For older computers with 4 GB of memory or a hard disk."  # fmt: skip
        yield Static(hint, classes="hint")
        yield Label("Hardware", classes="section")
        yield Checkbox("Newer kernel from Debian backports", value=opt.backports_kernel and online,
                       disabled=not online, id="backports")  # fmt: skip
        yield Static("For very new graphics cards and processors." + ("" if online else " Needs a network."),
                     classes="hint")  # fmt: skip
        if machine.nvidia:
            yield Checkbox("Install the NVIDIA driver (NVIDIA graphics card found)",
                           value=opt.nvidia != "no" and online, disabled=not online, id="nvidia")  # fmt: skip
            if machine.secure_boot:
                yield Static("Secure Boot is on: you confirm the driver's key once on the next start.",
                             classes="hint")  # fmt: skip
        yield Label("Web browser", classes="section")
        with RadioSet(id="browser", disabled=not online):
            for key, label in catalog.BROWSER_LABELS.items():
                yield RadioButton(label, value=(opt.browser == key) if online else key == "none", id=key)
        yield Label("Apps", classes="section")
        with RadioSet(id="bundle", disabled=not online):
            for key, label in catalog.BUNDLE_LABELS.items():
                yield RadioButton(label, value=(opt.bundle == key) if online else key == "minimal", id=key)
        if not online:
            yield Static(
                "Without a network, browsers and apps can be added after the install.", classes="hint"
            )

    def save(self) -> str | None:
        opt = self.cfg.options
        opt.lite = self.query_one("#lite", Checkbox).value
        opt.backports_kernel = self.query_one("#backports", Checkbox).value
        nvidia = self.query("#nvidia")
        opt.nvidia = ("yes" if nvidia.first(Checkbox).value else "no") if nvidia else "no"
        browser = self.query_one("#browser", RadioSet).pressed_button
        bundle = self.query_one("#bundle", RadioSet).pressed_button
        opt.browser = browser.id if browser else "none"
        opt.bundle = bundle.id if bundle else "minimal"
        return None


# --- 6. Summary -----------------------------------------------------------------------------


class SummaryScreen(StepScreen):
    title_text = "Ready to install"
    continue_label = "Install Klevix"

    def body(self) -> ComposeResult:
        cfg, machine = self.cfg, self.app.machine
        disk = next((d for d in machine.disks if d.path == cfg.disk.device), None)
        lang = next((name for loc, name, _ in catalog.LANGUAGES if loc == cfg.locale), cfg.locale)
        kb = next((label for lay, var, label in catalog.KEYBOARDS
                   if (lay, var) == (cfg.keyboard.layout, cfg.keyboard.variant)), cfg.keyboard.layout)  # fmt: skip
        net = {"dhcp": "Automatic (DHCP)", "static": f"Manual: {cfg.network.static.address}",
               "offline": "No network"}[cfg.network.mode]  # fmt: skip
        if cfg.network.wifi:
            net += f", wifi {cfg.network.wifi.ssid}"
        extras = [
            catalog.BROWSER_LABELS[cfg.options.browser],
            catalog.BUNDLE_LABELS[cfg.options.bundle].split(":")[0],
        ]
        if cfg.options.lite:
            extras.append("lite mode")
        if cfg.options.backports_kernel:
            extras.append("backports kernel")
        if cfg.options.nvidia == "yes":
            extras.append("NVIDIA driver")
        ssh = len(cfg.ssh.authorized_keys) + len(cfg.ssh.github_users)
        rows = [
            ("Language", lang),
            ("Keyboard", kb),
            ("Time zone", cfg.timezone.replace("_", " ")),
            ("Network", net),
            ("Disk", f"{cfg.disk.device}, {disk.description if disk else ''}: [$error]erased[/]"),
            ("Encryption", "On" if cfg.disk.encryption.enabled else "Off"),
            ("Account", f"{cfg.account.username} on {cfg.account.hostname}"),
            ("SSH keys", f"{ssh} source(s)" if ssh else "None yet"),
            ("Options", ", ".join(extras)),
        ]
        for key, value in rows:
            with Horizontal(classes="summary-row"):
                yield Static(f"[$muted]{key}[/]", classes="summary-key")
                yield Static(value, classes="summary-value")
        yield Static(
            "\nThe install starts when you choose Install Klevix and takes a few minutes.", classes="hint"
        )

    DEFAULT_CSS = """
    .summary-row { height: auto; }
    .summary-key { width: 14; }
    .summary-value { width: 1fr; }
    """

    def save(self) -> str | None:
        self.cfg.validate()
        return None

    def next_screen(self) -> Screen:
        return InstallScreen()


# --- 7. Install -----------------------------------------------------------------------------


class InstallScreen(StepScreen):
    title_text = "Installing Klevix"
    continue_label = "Restart now"

    def body(self) -> ComposeResult:
        yield Static("Preparing", id="stepname")
        yield ProgressBar(total=100, show_eta=False, id="progress")
        yield RichLog(id="tail", max_lines=400, wrap=False)
        yield Static("", id="notes")

    DEFAULT_CSS = """
    InstallScreen #tail { height: 12; width: 100%; }
    """

    def on_mount(self) -> None:
        self.app.installing = True
        self.query_one("#continue", Button).display = False
        self.query("#back").remove()
        tail = self.query_one("#tail", RichLog)
        self._listener = lambda line: self.app.ui_call(tail.write, line)
        self.app.install_log.listeners.append(self._listener)
        self.install()

    @work(thread=True, exclusive=True, group="install")
    def install(self) -> None:
        app = self.app

        def progress(fraction: float, title: str) -> None:
            app.call_from_thread(self.show_progress, fraction, title)

        try:
            installer = Installer(app.cfg, app.machine, Runner(app.install_log, dry_run=app.dry_run), progress,
                                  log_file=app.install_log.path)  # fmt: skip
            installer.run()
        except (InstallError, LookupError, ValueError, OSError) as exc:
            app.call_from_thread(self.failed, str(exc))
            return
        except Exception as exc:  # never leave the screen at a frozen progress bar
            app.install_log(f"unexpected error: {exc!r}")
            app.call_from_thread(self.failed, f"Unexpected error: {exc}")
            return
        app.call_from_thread(self.finished, installer.notes)

    def show_progress(self, fraction: float, title: str) -> None:
        self.query_one("#progress", ProgressBar).update(progress=round(fraction * 100))
        self.query_one("#stepname", Static).update(title)

    def finished(self, notes: list[str]) -> None:
        self.app.install_log.listeners.remove(self._listener)
        self.query_one("#stepname", Static).update("[$success]Klevix is installed.[/] Remove the installation "
                                                   "medium, then restart.")  # fmt: skip
        if notes:
            self.query_one("#notes", Static).update("\n".join(f"- {n}" for n in notes))
        button = self.query_one("#continue", Button)
        button.display = True
        button.focus()

    def failed(self, message: str) -> None:
        self.app.install_log.listeners.remove(self._listener)
        self.app.installing = False
        self.query_one("#stepname", Static).update("[$error]The install failed.[/] Nothing was changed after "
                                                   "the step that failed.")  # fmt: skip
        self.show_error(message + "\n\nF2 shows the full log, F3 opens a shell. Restart to try again.")
        button = self.query_one("#continue", Button)
        button.label = "Restart"
        button.display = True
        button.focus()

    def save(self) -> str | None:
        if not self.app.dry_run:
            subprocess.run(["systemctl", "reboot"], check=False)
        self.app.exit()
        return "Restarting..."


STEPS = [LanguageScreen, NetworkScreen, DiskScreen, AccountScreen, OptionsScreen, SummaryScreen]


# --- Install log (F2) -----------------------------------------------------------------------


class LogScreen(Screen):
    BINDINGS = [("escape", "app.pop_screen", "Close"), ("f2", "app.pop_screen", "Close")]

    def compose(self) -> ComposeResult:
        with Horizontal(id="topbar"):
            yield Static(BRAND, classes="brand", markup=True)
            yield Static(f"Install log  {self.app.install_log.path or ''}", classes="steps")
        yield RichLog(id="log", max_lines=5000, wrap=False, highlight=False)
        yield Footer()

    def on_mount(self) -> None:
        log = self.query_one("#log", RichLog)
        for line in self.app.install_log.lines:
            log.write(line)
        self._listener = lambda line: self.app.ui_call(log.write, line)
        self.app.install_log.listeners.append(self._listener)

    def on_unmount(self) -> None:
        if self._listener in self.app.install_log.listeners:
            self.app.install_log.listeners.remove(self._listener)
