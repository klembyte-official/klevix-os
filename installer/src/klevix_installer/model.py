# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""What to install: the answers of the UI or an autoinstall file.

The same structure is filled by the interactive screens and by the YAML
autoinstall file (see installer/README.md for the schema), so both paths run
the identical engine.
"""

from __future__ import annotations

import ipaddress
import re
import secrets
import string
from dataclasses import asdict, dataclass, field
from typing import Any

USERNAME_RE = re.compile(r"^[a-z_][a-z0-9_-]{0,31}$")
HOSTNAME_RE = re.compile(r"^(?!-)[a-z0-9-]{1,63}(?<!-)$")
RESERVED_USERS = {
    "root", "daemon", "bin", "sys", "sync", "games", "man", "lp", "mail", "news", "uucp",
    "proxy", "www-data", "backup", "list", "irc", "nobody", "systemd-network", "messagebus",
    "sshd", "klevix-test",
}  # fmt: skip

BROWSERS = ("firefox", "brave", "chromium", "none")
BUNDLES = ("minimal", "basic")
FINISH_ACTIONS = ("reboot", "poweroff", "wait")


class ConfigError(ValueError):
    """An answer is missing or invalid. The message is shown to the user."""


def suggest_hostname() -> str:
    alphabet = string.ascii_lowercase + string.digits
    return "klevix-" + "".join(secrets.choice(alphabet) for _ in range(6))


@dataclass
class Keyboard:
    layout: str = "us"
    variant: str = "intl"


@dataclass
class StaticAddress:
    interface: str = ""
    address: str = ""  # CIDR, e.g. 192.168.1.50/24
    gateway: str = ""
    dns: list[str] = field(default_factory=list)


@dataclass
class Wifi:
    ssid: str = ""
    password: str = ""


@dataclass
class Network:
    mode: str = "dhcp"  # "dhcp", "static" or "offline"
    static: StaticAddress = field(default_factory=StaticAddress)
    wifi: Wifi | None = None


@dataclass
class Encryption:
    enabled: bool = True
    passphrase: str = ""


@dataclass
class DiskChoice:
    device: str = ""  # /dev/... or "largest"
    strategy: str = "whole-disk"  # "dual-boot" and "manual" arrive in the beta
    encryption: Encryption = field(default_factory=Encryption)


@dataclass
class Account:
    full_name: str = ""
    username: str = ""
    password: str = ""
    password_hash: str = ""  # crypt(3) hash; autoinstall only
    hostname: str = field(default_factory=suggest_hostname)


@dataclass
class Ssh:
    authorized_keys: list[str] = field(default_factory=list)
    github_users: list[str] = field(default_factory=list)


@dataclass
class Options:
    lite: bool = False
    backports_kernel: bool = False
    nvidia: str = "auto"  # "auto", "yes" or "no"
    browser: str = "firefox"
    bundle: str = "minimal"


@dataclass
class InstallConfig:
    locale: str = "en_US.UTF-8"
    keyboard: Keyboard = field(default_factory=Keyboard)
    timezone: str = "Etc/UTC"
    network: Network = field(default_factory=Network)
    disk: DiskChoice = field(default_factory=DiskChoice)
    account: Account = field(default_factory=Account)
    ssh: Ssh = field(default_factory=Ssh)
    options: Options = field(default_factory=Options)
    kernel_args: list[str] = field(default_factory=list)
    late_commands: list[str] = field(default_factory=list)
    finish: str = "wait"

    def validate(self) -> None:
        validate_account(self.account)
        validate_network(self.network)
        if not self.disk.device:
            raise ConfigError("Choose a disk to install to.")
        if self.disk.strategy != "whole-disk":
            raise ConfigError(f"Disk layout '{self.disk.strategy}' arrives in the beta.")
        if self.disk.encryption.enabled:
            validate_passphrase(self.disk.encryption.passphrase)
        if self.options.browser not in BROWSERS:
            raise ConfigError(f"Unknown browser '{self.options.browser}'.")
        if self.options.bundle not in BUNDLES:
            raise ConfigError(f"Unknown app bundle '{self.options.bundle}'.")
        if self.options.nvidia not in ("auto", "yes", "no"):
            raise ConfigError("options.nvidia must be auto, yes or no.")
        if self.finish not in FINISH_ACTIONS:
            raise ConfigError(f"finish must be one of {', '.join(FINISH_ACTIONS)}.")

    def redacted(self) -> dict[str, Any]:
        """The configuration as a dict, safe to write to a log."""
        data = asdict(self)
        data["disk"]["encryption"]["passphrase"] = "***" if self.disk.encryption.passphrase else ""
        data["account"]["password"] = "***" if self.account.password else ""
        data["account"]["password_hash"] = "***" if self.account.password_hash else ""
        if data["network"]["wifi"]:
            data["network"]["wifi"]["password"] = "***"
        return data


def validate_account(account: Account) -> None:
    if not USERNAME_RE.match(account.username):
        raise ConfigError(
            "User name: start with a lowercase letter and use only lowercase letters, digits, - and _."
        )
    if account.username in RESERVED_USERS:
        raise ConfigError(f"User name: '{account.username}' is reserved by the system. Choose another one.")
    if not account.password and not account.password_hash:
        raise ConfigError("Password: choose a password.")
    if account.password and len(account.password) < 6:
        raise ConfigError("Password: use at least 6 characters.")
    if not HOSTNAME_RE.match(account.hostname):
        raise ConfigError("Computer name: use lowercase letters, digits and -, at most 63 characters.")


def validate_passphrase(passphrase: str) -> None:
    if len(passphrase) < 8:
        raise ConfigError("Passphrase: use at least 8 characters.")


def validate_network(network: Network) -> None:
    if network.mode not in ("dhcp", "static", "offline"):
        raise ConfigError(f"Unknown network mode '{network.mode}'.")
    if network.mode == "static":
        s = network.static
        try:
            iface = ipaddress.ip_interface(s.address)
        except ValueError:
            raise ConfigError("Address: enter it with its prefix, for example 192.168.1.50/24.") from None
        if iface.network.prefixlen == iface.max_prefixlen:
            raise ConfigError("Address: add the network prefix, for example /24.")
        net = iface.network
        if iface.version == 4 and net.prefixlen <= 30:
            if iface.ip == net.network_address:
                raise ConfigError(
                    f"Address: {iface.ip} is the network address of {net}. "
                    f"Use one from {net.network_address + 1} to {net.broadcast_address - 1}."
                )
            if iface.ip == net.broadcast_address:
                raise ConfigError(f"Address: {iface.ip} is the broadcast address of {net}. Use another one.")
        if s.gateway:
            try:
                gateway = ipaddress.ip_address(s.gateway)
            except ValueError:
                raise ConfigError(f"Gateway: '{s.gateway}' is not a valid address.") from None
            if gateway not in iface.network:
                raise ConfigError("Gateway: it must be in the same network as the address.")
            if gateway == iface.ip:
                raise ConfigError(
                    "Address: it is the same as the gateway. Each computer needs its own address."
                )
        for server in s.dns:
            try:
                ipaddress.ip_address(server)
            except ValueError:
                raise ConfigError(f"DNS servers: '{server}' is not a valid address.") from None
    if network.wifi is not None and not network.wifi.ssid:
        raise ConfigError("Wifi: choose or enter the network name.")


# --- Autoinstall YAML -----------------------------------------------------------------


def _section(data: dict[str, Any], key: str) -> dict[str, Any]:
    value = data.get(key) or {}
    if not isinstance(value, dict):
        raise ConfigError(f"autoinstall: '{key}' must be a mapping.")
    return value


def _str_list(value: Any, key: str) -> list[str]:
    if value is None:
        return []
    if isinstance(value, str):
        return [value]
    if not isinstance(value, list) or not all(isinstance(v, str) for v in value):
        raise ConfigError(f"autoinstall: '{key}' must be a list of strings.")
    return list(value)


def from_autoinstall(data: dict[str, Any]) -> tuple[InstallConfig, bool]:
    """Build a config from a parsed autoinstall file.

    Returns the config and whether the install is interactive (the UI opens
    pre-filled) or unattended.
    """
    if not isinstance(data, dict):
        raise ConfigError("autoinstall: the file must contain a mapping.")
    if data.get("version") != 1:
        raise ConfigError("autoinstall: 'version: 1' is required.")
    known = {
        "version", "interactive", "locale", "keyboard", "timezone", "network", "disk",
        "account", "ssh", "options", "kernel_args", "late_commands", "finish",
    }  # fmt: skip
    unknown = sorted(set(data) - known)
    if unknown:
        raise ConfigError(f"autoinstall: unknown keys: {', '.join(unknown)}.")

    cfg = InstallConfig()
    cfg.locale = str(data.get("locale", cfg.locale))
    kb = _section(data, "keyboard")
    layout = str(kb.get("layout", "us"))
    # "intl" is a variant of the US layout only; other layouts default to none.
    default_variant = "intl" if layout == "us" else ""
    cfg.keyboard = Keyboard(layout=layout, variant=str(kb.get("variant", default_variant) or ""))
    cfg.timezone = str(data.get("timezone", cfg.timezone))

    net = _section(data, "network")
    cfg.network.mode = str(net.get("mode", "dhcp"))
    if cfg.network.mode == "static":
        cfg.network.static = StaticAddress(
            interface=str(net.get("interface", "")),
            address=str(net.get("address", "")),
            gateway=str(net.get("gateway", "")),
            dns=_str_list(net.get("dns"), "network.dns"),
        )
    if net.get("wifi"):
        wifi = _section(net, "wifi")
        cfg.network.wifi = Wifi(ssid=str(wifi.get("ssid", "")), password=str(wifi.get("password", "")))

    disk = _section(data, "disk")
    enc = _section(disk, "encryption")
    cfg.disk = DiskChoice(
        device=str(disk.get("device", "")),
        strategy=str(disk.get("strategy", "whole-disk")),
        encryption=Encryption(
            enabled=bool(enc.get("enabled", True)),
            passphrase=str(enc.get("passphrase", "")),
        ),
    )

    acc = _section(data, "account")
    cfg.account = Account(
        full_name=str(acc.get("full_name", "")),
        username=str(acc.get("username", "")),
        password=str(acc.get("password", "")),
        password_hash=str(acc.get("password_hash", "")),
        hostname=str(acc.get("hostname") or suggest_hostname()),
    )

    ssh = _section(data, "ssh")
    cfg.ssh = Ssh(
        authorized_keys=_str_list(ssh.get("authorized_keys"), "ssh.authorized_keys"),
        github_users=_str_list(ssh.get("github_users"), "ssh.github_users"),
    )

    opt = _section(data, "options")
    cfg.options = Options(
        lite=bool(opt.get("lite", False)),
        backports_kernel=bool(opt.get("backports_kernel", False)),
        nvidia={True: "yes", False: "no"}.get(opt.get("nvidia"), str(opt.get("nvidia", "auto"))),
        browser=str(opt.get("browser", "firefox")),
        bundle=str(opt.get("bundle", "minimal")),
    )
    cfg.kernel_args = _str_list(data.get("kernel_args"), "kernel_args")
    cfg.late_commands = _str_list(data.get("late_commands"), "late_commands")
    cfg.finish = str(data.get("finish", "reboot"))

    interactive = bool(data.get("interactive", False))
    if not interactive:
        cfg.validate()
    return cfg, interactive
