# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""The bridge between the QML screens and the install engine.

QML keeps the form state; every page hands its values to a validate*/apply*
slot, which stores them in the shared InstallConfig (the same one the text
installer and autoinstall use) or returns an error message for the page.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import threading
import time
from pathlib import Path

from PySide6.QtCore import Property, QObject, Signal, Slot

from .. import catalog, network
from ..engine import Installer, InstallError
from ..hardware import Machine, is_online
from ..log import InstallLog
from ..model import (
    ConfigError,
    InstallConfig,
    Network,
    StaticAddress,
    Wifi,
    validate_account,
    validate_network,
    validate_passphrase,
)
from ..runner import Runner

# The launcher restarts the window with another keyboard layout when the
# installer exits with this status; the chosen language page values wait here.
RELAUNCH_STATUS = 20
RESUME_STATE = Path("/run/klevix/gui-state.json")


class Backend(QObject):
    progressChanged = Signal(float, str)
    logLine = Signal(str)
    installFinished = Signal(list)
    installFailed = Signal(str)
    networkApplied = Signal(bool, str)
    wifiScanned = Signal(list)
    onlineChanged = Signal()

    def __init__(self, cfg: InstallConfig, machine: Machine, log: InstallLog, dry_run: bool):
        super().__init__()
        self.cfg = cfg
        self.machine = machine
        self.log = log
        self.dry_run = dry_run
        self._online = False
        self._zones = catalog.timezones()
        if machine.low_memory:
            cfg.options.lite = True
        log.listeners.append(self.logLine.emit)

    # --- facts for the screens -------------------------------------------------------

    @Property(bool, constant=True)
    def dryRun(self) -> bool:
        return self.dry_run

    @Property(bool, notify=onlineChanged)
    def online(self) -> bool:
        return self._online

    @Property(bool, constant=True)
    def lowMemory(self) -> bool:
        return self.machine.low_memory

    @Property(bool, constant=True)
    def nvidia(self) -> bool:
        return self.machine.nvidia

    @Property(bool, constant=True)
    def secureBoot(self) -> bool:
        return self.machine.secure_boot

    @Property(list, constant=True)
    def languages(self) -> list:
        return [{"value": loc, "label": name} for loc, name, _ in catalog.LANGUAGES]

    @Property(list, constant=True)
    def keyboards(self) -> list:
        return [{"value": f"{lay}:{var}", "label": label} for lay, var, label in catalog.KEYBOARDS]

    @Property(list, constant=True)
    def timezones(self) -> list:
        return [{"value": z, "label": z.replace("_", " ")} for z in self._zones]

    @Property(list, constant=True)
    def interfaces(self) -> list:
        return list(self.machine.interfaces) or ["eth0"]

    @Property(bool, constant=True)
    def hasWifi(self) -> bool:
        return bool(self.machine.wifi_interfaces)

    @Property(list, constant=True)
    def disks(self) -> list:
        return [
            {
                "path": d.path,
                "label": d.description,
                "eligible": d.ineligible_reason() is None,
                "reason": d.ineligible_reason() or "",
                "windows": d.has_windows,
            }
            for d in self.machine.disks
        ]

    @Property(list, constant=True)
    def browsers(self) -> list:
        return [{"value": k, "label": v} for k, v in catalog.BROWSER_LABELS.items()]

    @Property(list, constant=True)
    def bundles(self) -> list:
        return [{"value": k, "label": v} for k, v in catalog.BUNDLE_LABELS.items()]

    @Property(str, constant=True)
    def suggestedHostname(self) -> str:
        return self.cfg.account.hostname

    @Property("QVariantMap", constant=True)
    def preset(self) -> dict:
        """Values from an interactive autoinstall file, to pre-fill the screens."""
        c = self.cfg
        return {
            "locale": c.locale,
            "keyboard": f"{c.keyboard.layout}:{c.keyboard.variant}",
            "timezone": c.timezone,
            "fullName": c.account.full_name,
            "username": c.account.username,
            "hostname": c.account.hostname,
            "lite": c.options.lite,
        }

    # --- helpers for the screens -----------------------------------------------------

    @Slot(str, result=str)
    def defaultTimezone(self, locale: str) -> str:
        return catalog.default_timezone(locale)

    @Slot(str, result=str)
    def suggestUsername(self, full_name: str) -> str:
        first = full_name.strip().split(" ")[0].lower() if full_name.strip() else ""
        return re.sub(r"[^a-z0-9_-]", "", first)

    @Slot(result=str)
    def addressesText(self) -> str:
        if self.dry_run:
            return "Connected (dry run)"
        addrs = network.addresses()
        return "Connected: " + ", ".join(addrs) if addrs else "Not connected"

    # --- pages -----------------------------------------------------------------------

    @Slot(str, str, str, result=str)
    def setLanguage(self, locale: str, keyboard: str, timezone: str) -> str:
        layout, _, variant = keyboard.partition(":")
        self.cfg.locale = locale
        self.cfg.keyboard.layout, self.cfg.keyboard.variant = layout, variant
        self.cfg.timezone = timezone or "Etc/UTC"
        if self._needs_relaunch(layout, variant):
            # cage cannot switch the keymap of a running session; restart the
            # window with the chosen layout so passwords are typed with it.
            RESUME_STATE.parent.mkdir(parents=True, exist_ok=True)
            RESUME_STATE.write_text(
                json.dumps(
                    {"locale": locale, "layout": layout, "variant": variant, "timezone": self.cfg.timezone}
                )
            )
            self.log(f"restarting the window with keyboard {layout}:{variant}")
            from PySide6.QtCore import QTimer
            from PySide6.QtGui import QGuiApplication

            QTimer.singleShot(0, lambda: QGuiApplication.exit(RELAUNCH_STATUS))
            return "async"
        return ""

    def _needs_relaunch(self, layout: str, variant: str) -> bool:
        if self.dry_run or os.environ.get("KLEVIX_GUI_RELAUNCH") != "1":
            return False
        active = (os.environ.get("XKB_DEFAULT_LAYOUT", ""), os.environ.get("XKB_DEFAULT_VARIANT", ""))
        return active != (layout, variant)

    @Slot(str, str, str, str, str, str, str, result=str)
    def setNetwork(self, mode, iface, address, gateway, dns, ssid, wifi_password) -> str:
        net = Network(mode=mode)
        if mode == "static":
            net.static = StaticAddress(iface, address.strip(), gateway.strip(), dns.replace(",", " ").split())
        if ssid and mode != "offline":
            net.wifi = Wifi(ssid=ssid, password=wifi_password)
        try:
            validate_network(net)
        except ConfigError as exc:
            return str(exc)
        self.cfg.network = net
        threading.Thread(target=self._connect, daemon=True).start()
        return ""

    def _connect(self) -> None:
        net = self.cfg.network
        if net.mode != "offline" and not self.dry_run:
            network.apply(net, Runner(self.log))
        online = net.mode != "offline" and (self.dry_run or is_online())
        if net.mode != "offline" and not online and not self.dry_run:
            for _ in range(5):
                time.sleep(1)
                if is_online():
                    online = True
                    break
        self._online = online
        self.onlineChanged.emit()
        self.networkApplied.emit(online, self.addressesText())

    @Slot()
    def scanWifi(self) -> None:
        def scan() -> None:
            found = [] if self.dry_run else network.scan_wifi()
            self.wifiScanned.emit([{"ssid": s, "signal": sig, "open": not sec} for s, sig, sec in found])

        threading.Thread(target=scan, daemon=True).start()

    @Slot(str, bool, str, str, result=str)
    def setDisk(self, path: str, encrypt: bool, pass1: str, pass2: str) -> str:
        disk = next((d for d in self.machine.disks if d.path == path), None)
        if disk is None or disk.ineligible_reason():
            return "Disk: choose a disk."
        if encrypt:
            try:
                validate_passphrase(pass1)
            except ConfigError as exc:
                return str(exc)
            if pass1 != pass2:
                return "Passphrase: the two entries do not match."
        self.cfg.disk.device = path
        self.cfg.disk.strategy = "whole-disk"
        self.cfg.disk.encryption.enabled = encrypt
        self.cfg.disk.encryption.passphrase = pass1 if encrypt else ""
        return ""

    @Slot(str, str, str, str, str, str, str, result=str)
    def setAccount(self, full_name, username, pw1, pw2, hostname, ssh_key, github) -> str:
        acc = self.cfg.account
        acc.full_name, acc.username, acc.password = full_name.strip(), username.strip(), pw1
        acc.hostname = hostname.strip().lower()
        if pw1 != pw2:
            return "Password: the two entries do not match."
        try:
            validate_account(acc)
        except ConfigError as exc:
            return str(exc)
        key = ssh_key.strip()
        if key and not key.startswith(("ssh-", "ecdsa-", "sk-")):
            return "SSH key: a public key starts with ssh-ed25519, ssh-rsa or ecdsa-."
        users = github.split()
        if users and not self._online:
            return "GitHub user name: importing keys needs a network. Paste the key instead."
        self.cfg.ssh.authorized_keys = [key] if key else []
        self.cfg.ssh.github_users = users
        return ""

    @Slot(bool, bool, bool, str, str)
    def setOptions(self, lite: bool, backports: bool, nvidia: bool, browser: str, bundle: str) -> None:
        opt = self.cfg.options
        opt.lite, opt.backports_kernel = lite, backports
        opt.nvidia = "yes" if nvidia else "no"
        opt.browser, opt.bundle = browser, bundle

    @Slot(result=list)
    def summary(self) -> list:
        c, m = self.cfg, self.machine
        disk = next((d for d in m.disks if d.path == c.disk.device), None)
        lang = next((n for loc, n, _ in catalog.LANGUAGES if loc == c.locale), c.locale)
        kb = next(
            (
                lb
                for lay, var, lb in catalog.KEYBOARDS
                if (lay, var) == (c.keyboard.layout, c.keyboard.variant)
            ),
            c.keyboard.layout,
        )
        net = {
            "dhcp": "Automatic (DHCP)",
            "static": f"Manual: {c.network.static.address}",
            "offline": "No network",
        }
        extras = [
            catalog.BROWSER_LABELS[c.options.browser],
            catalog.BUNDLE_LABELS[c.options.bundle].split(":")[0],
        ]
        if c.options.lite:
            extras.append("lite mode")
        if c.options.backports_kernel:
            extras.append("backports kernel")
        if c.options.nvidia == "yes":
            extras.append("NVIDIA driver")
        keys = len(c.ssh.authorized_keys) + len(c.ssh.github_users)
        return [
            ["Language", lang],
            ["Keyboard", kb],
            ["Time zone", c.timezone.replace("_", " ")],
            ["Network", net[c.network.mode] + (f", wifi {c.network.wifi.ssid}" if c.network.wifi else "")],
            ["Disk", f"{c.disk.device}, {disk.description if disk else ''} (erased)"],
            ["Encryption", "On" if c.disk.encryption.enabled else "Off"],
            ["Account", f"{c.account.username} on {c.account.hostname}"],
            ["SSH keys", f"{keys} source(s)" if keys else "None"],
            ["Options", ", ".join(extras)],
        ]

    # --- install -----------------------------------------------------------------------

    @Slot()
    def startInstall(self) -> None:
        threading.Thread(target=self._install, daemon=True).start()

    def _install(self) -> None:
        try:
            self.cfg.validate()
            installer = Installer(
                self.cfg,
                self.machine,
                Runner(self.log, dry_run=self.dry_run),
                lambda fraction, title: self.progressChanged.emit(fraction, title),
                log_file=self.log.path,
            )
            installer.run()
        except (InstallError, ConfigError, LookupError, ValueError, OSError) as exc:
            self.installFailed.emit(str(exc))
            return
        except Exception as exc:  # never leave the screen at a frozen progress bar
            self.log(f"unexpected error: {exc!r}")
            self.installFailed.emit(f"Unexpected error: {exc}")
            return
        self.installFinished.emit(installer.notes)

    @Slot(result=str)
    def fullLog(self) -> str:
        return "\n".join(self.log.lines)

    @Slot()
    def restart(self) -> None:
        if not self.dry_run:
            subprocess.run(["systemctl", "reboot"], check=False)
