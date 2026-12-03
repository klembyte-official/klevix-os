# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Contents of the configuration files written into the installed system.

Pure functions: they take answers and UUIDs and return text, so they are
unit-tested without a disk.
"""

from __future__ import annotations

import ipaddress
import uuid

from .model import InstallConfig, Network
from .storage import BTRFS_OPTIONS, StoragePlan

# Ranges that count as "the local network" for SSH in the firewall.
LAN_RANGES = ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "fe80::/10", "fc00::/7")


def fstab(plan: StoragePlan, btrfs_uuid: str, boot_uuid: str, esp_uuid: str) -> str:
    lines = [
        "# /etc/fstab: written by the Klevix installer",
        "# <file system> <mount point> <type> <options> <dump> <pass>",
    ]
    for subvol, mountpoint in plan.all_subvolumes:
        options = f"{BTRFS_OPTIONS},subvol={subvol}"
        if subvol == "@swap":
            options = f"noatime,subvol={subvol}"
        lines.append(f"UUID={btrfs_uuid} {mountpoint} btrfs {options} 0 0")
    lines.append(f"UUID={boot_uuid} /boot ext4 noatime 0 2")
    lines.append(f"UUID={esp_uuid} /boot/efi vfat umask=0077 0 1")
    if plan.swapfile_mib:
        lines.append("/swap/swapfile none swap defaults,pri=10 0 0")
    return "\n".join(lines) + "\n"


def crypttab(plan: StoragePlan, luks_uuid: str) -> str:
    # discard: TRIM through LUKS keeps SSDs fast; it reveals which blocks are
    # free, an accepted trade-off on desktops.
    return f"{plan.luks_name} UUID={luks_uuid} none luks,discard\n"


def hostname(cfg: InstallConfig) -> str:
    return cfg.account.hostname + "\n"


def hosts(cfg: InstallConfig) -> str:
    name = cfg.account.hostname
    return (
        "127.0.0.1\tlocalhost\n"
        f"127.0.1.1\t{name}\n"
        "\n"
        "::1\tlocalhost ip6-localhost ip6-loopback\n"
        "ff02::1\tip6-allnodes\n"
        "ff02::2\tip6-allrouters\n"
    )


def locale_gen(cfg: InstallConfig) -> str:
    locales = {cfg.locale, "en_US.UTF-8"}
    return "".join(f"{loc} UTF-8\n" for loc in sorted(locales))


def default_locale(cfg: InstallConfig) -> str:
    return f"LANG={cfg.locale}\n"


def keyboard(cfg: InstallConfig) -> str:
    return (
        "# Written by the Klevix installer. See keyboard(5).\n"
        'XKBMODEL="pc105"\n'
        f'XKBLAYOUT="{cfg.keyboard.layout}"\n'
        f'XKBVARIANT="{cfg.keyboard.variant}"\n'
        'XKBOPTIONS=""\n'
        'BACKSPACE="guess"\n'
    )


def kxkbrc(cfg: InstallConfig) -> str:
    """The keyboard layout for Plasma (~/.config/kxkbrc)."""
    return (
        "[Layout]\n"
        f"LayoutList={cfg.keyboard.layout}\n"
        f"VariantList={cfg.keyboard.variant}\n"
        "Use=true\n"
    )


def nm_connections(network: Network) -> dict[str, str]:
    """NetworkManager keyfiles by file name. DHCP on ethernet needs none."""
    files: dict[str, str] = {}
    if network.mode == "static":
        s = network.static
        iface = ipaddress.ip_interface(s.address)
        family = "ipv4" if iface.version == 4 else "ipv6"
        other = "ipv6" if family == "ipv4" else "ipv4"
        dns = ";".join(s.dns) + (";" if s.dns else "")
        address = f"{iface.with_prefixlen}" + (f",{s.gateway}" if s.gateway else "")
        body = [
            "[connection]",
            "id=Wired (static)",
            f"uuid={uuid.uuid4()}",
            "type=ethernet",
        ]
        if s.interface:
            body.append(f"interface-name={s.interface}")
        body += [
            "autoconnect=true",
            "",
            f"[{family}]",
            "method=manual",
            f"address1={address}",
        ]
        if dns:
            body.append(f"dns={dns}")
        body += ["", f"[{other}]", "method=auto" if other == "ipv6" else "method=disabled", ""]
        files["klevix-static.nmconnection"] = "\n".join(body)
    if network.wifi is not None:
        w = network.wifi
        body = [
            "[connection]",
            f"id={w.ssid}",
            f"uuid={uuid.uuid4()}",
            "type=wifi",
            "autoconnect=true",
            "",
            "[wifi]",
            "mode=infrastructure",
            f"ssid={w.ssid}",
            "",
        ]
        if w.password:
            body += ["[wifi-security]", "key-mgmt=wpa-psk", f"psk={w.password}", ""]
        body += ["[ipv4]", "method=auto", "", "[ipv6]", "method=auto", ""]
        files["klevix-wifi.nmconnection"] = "\n".join(body)
    return files


def authorized_keys(keys: list[str]) -> str:
    seen: list[str] = []
    for key in keys:
        for line in key.splitlines():
            line = line.strip()
            if line and not line.startswith("#") and line not in seen:
                seen.append(line)
    return "".join(f"{k}\n" for k in seen)


def ufw_commands() -> list[list[str]]:
    """ufw calls that only update its rule files (ufw is still disabled when they run)."""
    cmds = [
        ["ufw", "--force", "default", "deny", "incoming"],
        ["ufw", "--force", "default", "allow", "outgoing"],
    ]
    for cidr in LAN_RANGES:
        cmds.append(
            [
                "ufw",
                "allow",
                "from",
                cidr,
                "to",
                "any",
                "port",
                "22",
                "proto",
                "tcp",
                "comment",
                "SSH from the LAN",
            ]
        )
    return cmds


def snapper_root_config(template: str) -> str:
    """The snapper "root" config: snapshots before updates only, a short history."""
    overrides = {
        "SUBVOLUME": '"/"',
        "FSTYPE": '"btrfs"',
        "TIMELINE_CREATE": '"no"',
        "TIMELINE_CLEANUP": '"yes"',
        "NUMBER_CLEANUP": '"yes"',
        "NUMBER_LIMIT": '"10"',
        "NUMBER_LIMIT_IMPORTANT": '"5"',
        "SPACE_LIMIT": '"0.3"',
        "FREE_LIMIT": '"0.2"',
        "ALLOW_GROUPS": '"sudo"',
        "SYNC_ACL": '"yes"',
    }
    lines = []
    for line in template.splitlines():
        key = line.split("=", 1)[0].strip() if "=" in line and not line.lstrip().startswith("#") else None
        if key in overrides:
            lines.append(f"{key}={overrides.pop(key)}")
        else:
            lines.append(line)
    lines += [f"{k}={v}" for k, v in overrides.items()]
    return "\n".join(lines) + "\n"


def grub_defaults(cfg: InstallConfig) -> str:
    """Per-machine kernel parameters, added to the Klevix defaults (quiet, splash)."""
    lines = ["# Written by the Klevix installer for this machine."]
    if cfg.kernel_args:
        lines.append(f'GRUB_CMDLINE_LINUX_DEFAULT="$GRUB_CMDLINE_LINUX_DEFAULT {" ".join(cfg.kernel_args)}"')
    return "\n".join(lines) + "\n"
