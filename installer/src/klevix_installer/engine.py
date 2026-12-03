# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""The install itself: partition, unpack the system image, configure, boot loader.

The engine is the same for the interactive UI and for autoinstall. It reports
progress as (fraction 0..1, step title) through a callback and writes every
command to the log.
"""

from __future__ import annotations

import json
import re
import time
import urllib.request
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

from . import catalog, network, system_files
from .hardware import Machine, is_online
from .model import InstallConfig
from .runner import CommandError, Runner
from .storage import StoragePlan, make_plan

SQUASHFS = "/run/live/medium/live/filesystem.squashfs"
LIVE_ONLY_LIST = "/usr/share/klevix/live-only.list"
TARGET = "/target"
STATE_DIR = "/var/log/klevix-installer"


class InstallError(RuntimeError):
    """The install failed; the message is shown to the user."""


@dataclass
class Step:
    title: str
    weight: float
    run: Callable[[], None]


ProgressFn = Callable[[float, str], None]


class Installer:
    def __init__(
        self,
        cfg: InstallConfig,
        machine: Machine,
        runner: Runner,
        progress: ProgressFn,
        *,
        target: str = TARGET,
        squashfs: str = SQUASHFS,
        live_only_list: str = LIVE_ONLY_LIST,
        autoinstall_dir: str | None = None,
        log_file: str | None = None,
    ):
        self.log_file = log_file
        self.cfg = cfg
        self.machine = machine
        self.r = runner
        self.progress = progress
        self.target = target
        self.squashfs = squashfs
        self.live_only_list = live_only_list
        self.autoinstall_dir = autoinstall_dir
        self.plan: StoragePlan = make_plan(
            machine.disks,
            cfg.disk.device,
            cfg.disk.strategy,
            cfg.disk.encryption.enabled,
            machine.ram_bytes,
        )
        self.online = False
        self.notes: list[str] = []  # shown to the user when the install ends
        self._done = 0.0
        self._total = 1.0
        self._step_weight = 0.0
        self.started = 0.0

    # --- helpers ---------------------------------------------------------------------

    def t(self, path: str) -> str:
        return self.target + path

    def in_target(self, cmd: list[str], **kwargs) -> str:
        return self.r.chroot(self.target, cmd, **kwargs)

    def sub_progress(self, fraction: float, title: str) -> None:
        overall = (self._done + self._step_weight * max(0.0, min(fraction, 1.0))) / self._total
        self.progress(overall, title)

    def uuid_of(self, device: str) -> str:
        out = self.r.run(["blkid", "-s", "UUID", "-o", "value", device]).strip()
        return out or "00000000-0000-0000-0000-000000000000"

    # --- orchestration ---------------------------------------------------------------

    def steps(self) -> list[Step]:
        return [
            Step("Preparing", 1, self.prepare),
            Step("Partitioning the disk", 1, self.partition),
            Step("Encrypting the disk", 2, self.encrypt),
            Step("Creating file systems", 1, self.filesystems),
            Step("Copying the system", 30, self.copy_system),
            Step("Configuring the system", 5, self.configure),
            Step("Removing the installer", 4, self.purge_live),
            Step("Installing your choices", 12, self.extras),
            Step("Installing the boot loader", 6, self.bootloader),
            Step("Running autoinstall commands", 1, self.late_commands),
            Step("Finishing", 1, self.finish),
        ]

    def run(self) -> None:
        self.started = time.monotonic()
        steps = self.steps()
        self._total = sum(s.weight for s in steps)
        self.r.log("config: " + json.dumps(self.cfg.redacted(), sort_keys=True))
        self.r.log(f"plan: {self.plan}")
        try:
            for step in steps:
                self._step_weight = step.weight
                self.sub_progress(0, step.title)
                step.run()
                self._done += step.weight
            self.progress(1.0, "Klevix is installed")
        except CommandError as exc:
            self.r.log(f"FAILED: {exc}")
            self.cleanup()
            raise InstallError(str(exc)) from exc
        except Exception as exc:
            self.r.log(f"FAILED: {exc!r}")
            self.cleanup()
            raise

    @property
    def elapsed(self) -> float:
        return time.monotonic() - self.started

    # --- steps -----------------------------------------------------------------------

    def prepare(self) -> None:
        self.cleanup()
        self.apply_live_network()
        self.online = self.cfg.network.mode != "offline" and (self.r.dry_run or is_online())
        self.r.log(f"online: {self.online}")
        keys = list(self.cfg.ssh.authorized_keys)
        for user in self.cfg.ssh.github_users:
            if not self.online:
                self.notes.append(f"No network: SSH keys of GitHub user {user} were not imported.")
                continue
            keys.append(self.fetch_github_keys(user))
        self.ssh_keys = system_files.authorized_keys(keys)

    def apply_live_network(self) -> None:
        network.apply(self.cfg.network, self.r)

    def fetch_github_keys(self, user: str) -> str:
        if self.r.dry_run:
            return f"ssh-ed25519 AAAA-dry-run {user}@github"
        url = f"https://github.com/{user}.keys"
        try:
            with urllib.request.urlopen(url, timeout=15) as resp:
                keys = resp.read().decode()
        except OSError as exc:
            self.notes.append(f"Could not import the SSH keys of GitHub user {user}: {exc}")
            return ""
        if not keys.strip():
            self.notes.append(f"GitHub user {user} has no public SSH keys.")
        self.r.log(f"imported {len(keys.splitlines())} SSH key(s) of GitHub user {user}")
        return keys

    def partition(self) -> None:
        disk = self.plan.disk
        self.r.run(["wipefs", "--all", "--force", disk])
        self.r.run(["sgdisk", "--zap-all", disk])
        self.r.run(["sgdisk", *self.plan.sgdisk_args(), disk])
        self.r.run(["partprobe", disk], check=False)
        self.r.run(["udevadm", "settle"])
        for spec in self.plan.partitions:
            # Leftover signatures at the new partition starts confuse blkid.
            self.r.run(["wipefs", "--all", "--force", self.plan.path_of(spec.role)], check=False)

    def encrypt(self) -> None:
        if not self.plan.encrypted:
            return
        root = self.plan.path_of("root")
        passphrase = self.cfg.disk.encryption.passphrase
        self.r.run(
            ["cryptsetup", "luksFormat", "--type", "luks2", "--batch-mode", "--label", "klevix-root",
             "--key-file", "-", root],
            input=passphrase,
        )  # fmt: skip
        self.r.run(
            ["cryptsetup", "open", "--allow-discards", "--key-file", "-", root, self.plan.luks_name],
            input=passphrase,
        )

    def filesystems(self) -> None:
        p = self.plan
        self.r.run(["mkfs.vfat", "-F", "32", "-n", "EFI", p.path_of("esp")])
        self.r.run(["mkfs.ext4", "-F", "-q", "-L", "klevix-boot", p.path_of("boot")])
        self.r.run(["mkfs.btrfs", "-f", "-q", "-L", "klevix", p.root_device])

        top = "/run/klevix/btrfs-top"
        self.r.run(["mkdir", "-p", top, self.target])
        self.r.run(["mount", p.root_device, top])
        for subvol, _ in p.all_subvolumes:
            self.r.run(["btrfs", "subvolume", "create", f"{top}/{subvol}"])
        self.r.run(["umount", top])

        opts = "noatime,compress=zstd:1,space_cache=v2"
        for subvol, mountpoint in p.all_subvolumes:
            where = self.target if mountpoint == "/" else self.t(mountpoint)
            self.r.run(["mkdir", "-p", where])
            self.r.run(["mount", "-o", f"{opts},subvol={subvol}", p.root_device, where])
        self.r.run(["mkdir", "-p", self.t("/boot")])
        self.r.run(["mount", p.path_of("boot"), self.t("/boot")])
        self.r.run(["mkdir", "-p", self.t("/boot/efi")])
        self.r.run(["mount", p.path_of("esp"), self.t("/boot/efi")])
        if p.swapfile_mib:
            self.r.run(
                [
                    "btrfs",
                    "filesystem",
                    "mkswapfile",
                    "--size",
                    f"{p.swapfile_mib}m",
                    self.t("/swap/swapfile"),
                ]
            )

    def copy_system(self) -> None:
        pattern = re.compile(r"^\s*(\d{1,3})\s*$")

        def on_line(line: str) -> None:
            m = pattern.match(line)
            if m:
                self.sub_progress(int(m.group(1)) / 100, "Copying the system")

        self.r.stream(
            ["unsquashfs", "-f", "-d", self.target, "-percentage", self.squashfs],
            on_line,
        )
        for path in ("/dev", "/proc", "/sys", "/run"):
            self.r.run(["mkdir", "-p", self.t(path)])
            self.r.run(["mount", "--rbind", path, self.t(path)])
            self.r.run(["mount", "--make-rslave", self.t(path)])
        # Name resolution inside the chroot for optional downloads.
        self.r.run(
            ["cp", "--remove-destination", "/etc/resolv.conf", self.t("/etc/resolv.conf")], check=False
        )

    def configure(self) -> None:
        p, cfg = self.plan, self.cfg
        btrfs_uuid = self.uuid_of(p.root_device)
        self.r.write(
            self.t("/etc/fstab"),
            system_files.fstab(
                p, btrfs_uuid, self.uuid_of(p.path_of("boot")), self.uuid_of(p.path_of("esp"))
            ),
        )
        if p.encrypted:
            self.r.write(
                self.t("/etc/crypttab"), system_files.crypttab(p, self.uuid_of(p.path_of("root"))), 0o600
            )

        self.r.write(self.t("/etc/hostname"), system_files.hostname(cfg))
        self.r.write(self.t("/etc/hosts"), system_files.hosts(cfg))
        self.r.write(self.t("/etc/locale.gen"), system_files.locale_gen(cfg))
        self.in_target(["locale-gen"])
        self.r.write(self.t("/etc/default/locale"), system_files.default_locale(cfg))
        self.r.write(self.t("/etc/default/keyboard"), system_files.keyboard(cfg))
        # The disk passphrase is typed before the system starts: the initial
        # RAM disk carries the chosen keymap (built in the bootloader step).
        self.r.write(self.t("/etc/initramfs-tools/conf.d/klevix-keymap"), "KEYMAP=y\n")
        # The initramfs hook copies console-setup's cached keymap: rebuild it.
        self.in_target(["setupcon", "--force", "--save-only"], check=False)
        self.r.run(["ln", "-sf", f"/usr/share/zoneinfo/{cfg.timezone}", self.t("/etc/localtime")])
        self.r.write(self.t("/etc/timezone"), cfg.timezone + "\n")

        # Per-machine identity is created on first boot, not copied from the image.
        self.r.write(self.t("/etc/machine-id"), "")
        self.r.run(["rm", "-f", self.t("/var/lib/dbus/machine-id")])
        self.r.run(["find", self.t("/etc/ssh"), "-maxdepth", "1", "-name", "ssh_host_*", "-delete"])
        self.in_target(["ssh-keygen", "-A"])

        for name, content in system_files.nm_connections(cfg.network).items():
            self.r.write(self.t(f"/etc/NetworkManager/system-connections/{name}"), content, 0o600)

        self.create_user()
        self.configure_firewall()
        self.configure_snapper()

        if cfg.options.lite:
            self.r.write(self.t("/etc/klevix/lite"), "")
        self.r.write(self.t("/etc/default/grub.d/90-klevix-machine.cfg"), system_files.grub_defaults(cfg))
        parked = self.t("/etc/apt/sources.list.d/klevix.sources.parked")
        if self.r.dry_run or Path(parked).exists():
            self.r.run(["mv", parked, self.t("/etc/apt/sources.list.d/klevix.sources")])
        self.r.write(self.t(f"{STATE_DIR}/config.json"), json.dumps(cfg.redacted(), indent=2) + "\n", 0o600)

    def create_user(self) -> None:
        acc = self.cfg.account
        groups = []
        for group in ("sudo", "adm", "plugdev", "netdev", "lpadmin", "video", "audio", "render"):
            out = self.in_target(["getent", "group", group], check=False)
            if out.strip() or self.r.dry_run:
                groups.append(group)
        cmd = ["useradd", "--create-home", "--shell", "/usr/bin/zsh", "--groups", ",".join(groups)]
        if acc.full_name:
            cmd += ["--comment", acc.full_name]
        self.in_target([*cmd, acc.username])
        if acc.password_hash:
            self.in_target(["chpasswd", "--encrypted"], input=f"{acc.username}:{acc.password_hash}\n")
        else:
            self.in_target(["chpasswd"], input=f"{acc.username}:{acc.password}\n")
        self.in_target(["passwd", "--lock", "root"])
        # Plasma keeps its own layout setting; start it with the chosen one.
        home = f"/home/{acc.username}"
        self.r.write(self.t(f"{home}/.config/kxkbrc"), system_files.kxkbrc(self.cfg))
        self.in_target(["chown", "-R", f"{acc.username}:{acc.username}", f"{home}/.config"])
        if self.ssh_keys:
            home = f"/home/{acc.username}"
            self.r.write(self.t(f"{home}/.ssh/authorized_keys"), self.ssh_keys, 0o600)
            self.in_target(["chmod", "700", f"{home}/.ssh"])
            self.in_target(["chown", "-R", f"{acc.username}:{acc.username}", f"{home}/.ssh"])
        else:
            self.notes.append(
                "SSH is on but accepts keys only, and none were added. Add one later in ~/.ssh/authorized_keys."
            )

    def configure_firewall(self) -> None:
        for cmd in system_files.ufw_commands():
            self.in_target(cmd)
        conf = self.t("/etc/ufw/ufw.conf")
        self.r.run(["sed", "-i", "s/^ENABLED=.*/ENABLED=yes/", conf])

    def configure_snapper(self) -> None:
        template = Path(self.t("/usr/share/snapper/config-templates/default"))
        text = template.read_text() if template.exists() else ""
        self.r.write(self.t("/etc/snapper/configs/root"), system_files.snapper_root_config(text), 0o640)
        self.r.write(self.t("/etc/default/snapper"), 'SNAPPER_CONFIGS="root"\n')
        self.r.run(["chmod", "750", self.t("/.snapshots")])

    def purge_live(self) -> None:
        packages = []
        path = Path(self.live_only_list)
        if path.exists():
            for line in path.read_text().splitlines():
                line = line.split("#", 1)[0].strip()
                if line:
                    packages.append(line)
        elif self.r.dry_run:
            packages = ["live-boot", "live-config", "klevix-installer"]
        installed = []
        for pkg in packages:
            status = self.in_target(["dpkg-query", "-W", "-f=${db:Status-Abbrev}", pkg], check=False)
            if status.startswith("ii") or self.r.dry_run:
                installed.append(pkg)
        if installed:
            self.in_target(["apt-get", "purge", "-y", "-q", *installed])
        self.in_target(["apt-get", "autoremove", "--purge", "-y", "-q"])

    def extras(self) -> None:
        opts = self.cfg.options
        wanted: list[str] = []
        wanted += catalog.BROWSER_PACKAGES[opts.browser]
        wanted += catalog.BUNDLE_PACKAGES[opts.bundle]
        nvidia = opts.nvidia == "yes" or (opts.nvidia == "auto" and self.machine.nvidia)
        if not (wanted or nvidia or opts.backports_kernel):
            return
        if not self.online:
            self.notes.append(
                "No network during the install: the browser, app bundle, NVIDIA driver and backports kernel "
                "were skipped. Install them later with 'klevix install'."
            )
            return

        if opts.browser == "brave":
            self.add_brave_repository()
        if opts.backports_kernel:
            self.r.write(
                self.t("/etc/apt/sources.list.d/debian-backports.sources"),
                "Types: deb\nURIs: http://deb.debian.org/debian\nSuites: trixie-backports\n"
                "Components: main contrib non-free non-free-firmware\n"
                "Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg\n",
            )
        self.sub_progress(0.05, "Downloading package lists")
        # The Klevix repository may not hold this build yet; Debian's must work.
        self.in_target(["apt-get", "update", "-q"], check=False)

        # The disk is already written: a failed download must not stop the
        # install before the boot loader. Each part that fails becomes a note.
        if opts.backports_kernel:
            self.sub_progress(0.2, "Installing the backports kernel")
            self.optional(
                "the backports kernel",
                lambda: self.in_target(
                    ["apt-get", "install", "-y", "-q", "-t", "trixie-backports", "linux-image-amd64"]
                ),
            )
        if nvidia:
            self.sub_progress(0.4, "Installing the NVIDIA driver")
            self.optional("the NVIDIA driver", self.install_nvidia)
        if wanted:
            self.sub_progress(0.6, "Installing apps")
            self.optional(
                "the browser and apps",
                lambda: self.in_target(
                    ["apt-get", "install", "-y", "-q", "--no-install-recommends", *wanted]
                ),
            )

    def optional(self, what: str, action) -> None:
        try:
            action()
        except CommandError as exc:
            self.r.log(f"{what} could not be installed: {exc}")
            # Leave the package database consistent for the steps that follow.
            self.in_target(["dpkg", "--configure", "-a"], check=False)
            self.notes.append(
                f"{what[0].upper()}{what[1:]} could not be installed (see the install log). "
                "Try again later with 'klevix update' or the software centre."
            )

    def add_brave_repository(self) -> None:
        keyring = self.t("/usr/share/keyrings/brave-browser-archive-keyring.gpg")
        self.r.run(["curl", "-fsSL", "-o", keyring, catalog.BRAVE_KEY_URL])
        self.r.write(self.t("/etc/apt/sources.list.d/brave-browser.sources"), catalog.BRAVE_SOURCE)

    def install_nvidia(self) -> None:
        # DKMS builds the module for every installed kernel: the headers must
        # come from the same suite as the kernel (backports when chosen).
        headers = ["apt-get", "install", "-y", "-q", "linux-headers-amd64"]
        if self.cfg.options.backports_kernel:
            headers[4:4] = ["-t", "trixie-backports"]
        self.in_target(headers)
        self.in_target(["apt-get", "install", "-y", "-q", "nvidia-driver", "firmware-misc-nonfree"])
        if not self.machine.secure_boot:
            return
        # DKMS signs the NVIDIA modules with its own key; the firmware only
        # trusts it after the user confirms it once in MokManager.
        pub = "/var/lib/dkms/mok.pub"
        password = self.cfg.account.password
        if not password:
            self.notes.append(
                "Secure Boot is on: enroll the NVIDIA module key with 'sudo mokutil --import /var/lib/dkms/mok.pub'."
            )
            return
        hash_file = "/root/.klevix-mok-hash"
        # SHA-512 crypt, the format of `mokutil --generate-hash`; the password
        # goes over stdin so it never shows in a process list or the log.
        crypted = self.in_target(
            ["openssl", "passwd", "-6", "-stdin"], input=password + "\n", quiet=True
        ).strip()  # quiet: the hash stays out of the log
        self.r.write(self.t(hash_file), crypted + "\n", 0o600)
        self.in_target(["mokutil", "--import", pub, "--hash-file", hash_file])
        self.r.run(["rm", "-f", self.t(hash_file)])
        self.notes.append(
            "NVIDIA with Secure Boot: on the next start a blue MOK screen appears. Choose 'Enroll MOK', "
            "'Continue', 'Yes', and enter your account password."
        )

    def bootloader(self) -> None:
        self.sub_progress(0.1, "Building the initial RAM disk")
        self.in_target(["update-initramfs", "-u", "-k", "all"])
        self.sub_progress(0.6, "Installing GRUB")
        if self.machine.firmware == "uefi":
            # Debian's signed GRUB looks for its config under EFI/debian, so the
            # directory keeps that name; the firmware entry is labelled Klevix.
            self.in_target(
                ["grub-install", "--target=x86_64-efi", "--efi-directory=/boot/efi", "--bootloader-id=debian",
                 "--uefi-secure-boot", "--force-extra-removable", "--recheck"]
            )  # fmt: skip
            self.label_efi_entry()
        else:
            self.in_target(["grub-install", "--target=i386-pc", "--recheck", self.plan.disk])
        self.in_target(["update-grub"])

    def label_efi_entry(self) -> None:
        """Replace grub-install's "debian" firmware entry with one labelled Klevix.

        Only entries for this ESP, or for partitions that no longer exist (an
        earlier install on the erased disk), are removed: another Debian or
        Klevix on a second disk keeps its entry.
        """
        esp_number = next(p.number for p in self.plan.partitions if p.role == "esp")
        esp_partuuid = (
            self.r.run(["blkid", "-s", "PARTUUID", "-o", "value", self.plan.path_of("esp")], check=False)
            .strip()
            .lower()
        )
        present = {
            line.strip().lower()
            for line in self.r.run(["lsblk", "-nro", "PARTUUID"], check=False).splitlines()
            if line.strip()
        }
        out = self.in_target(["efibootmgr", "--verbose"], check=False)
        for match in re.finditer(r"^Boot([0-9A-Fa-f]{4})\*?\s+(?:debian|Klevix)\b(.*)$", out, re.MULTILINE):
            num, rest = match.group(1), match.group(2).lower()
            found = re.search(r"hd\([^,]*,gpt,([0-9a-f-]{36})", rest)
            partuuid = found.group(1) if found else ""
            if partuuid and partuuid != esp_partuuid and partuuid in present:
                continue  # an install on another partition or disk
            self.in_target(["efibootmgr", "--quiet", "--delete-bootnum", "--bootnum", num], check=False)
        self.in_target(
            ["efibootmgr", "--quiet", "--create", "--disk", self.plan.disk, "--part", str(esp_number),
             "--label", "Klevix", "--loader", "\\EFI\\debian\\shimx64.efi"],
            check=False,
        )  # fmt: skip

    def late_commands(self) -> None:
        env = {"TARGET": self.target}
        if self.autoinstall_dir:
            env["KLEVIX_AUTOINSTALL_DIR"] = self.autoinstall_dir
        for command in self.cfg.late_commands:
            self.r.run(["sh", "-c", command], env=env)

    def finish(self) -> None:
        # NetworkManager rewrites /etc/resolv.conf on first boot.
        # Do the one-time work systemd would otherwise do on the first boot
        # (ldconfig.service and systemd-update-done run when /usr is newer
        # than the .updated stamps): the first start is as fast as the rest.
        self.in_target(["ldconfig"], check=False)
        self.r.run(["touch", self.t("/etc/.updated"), self.t("/var/.updated")], check=False)
        if self.log_file:
            self.r.run(["cp", self.log_file, self.t(f"{STATE_DIR}/install.log")], check=False)
            self.r.run(["chmod", "600", self.t(f"{STATE_DIR}/install.log")], check=False)
        self.r.run(["sync"])
        self.cleanup()

    def cleanup(self) -> None:
        """Unmount everything under the target and close the LUKS volume (idempotent).

        Unmounting takes a moment to release the devices (udev, the kernel's
        writeback), so each step is retried quietly before falling back.
        """
        self.r.run(["swapoff", "-a"], check=False, quiet=True)
        self.r.run(["udevadm", "settle"], check=False, quiet=True)
        for path in (self.target, "/run/klevix/btrfs-top"):
            if not self.retry(["umount", "--recursive", path], ignore=("not mounted", "no mount point")):
                self.r.run(["umount", "--recursive", "--lazy", path], check=False, quiet=True)
        mapped = Path(f"/dev/mapper/{self.plan.luks_name}").exists() or self.r.dry_run
        if mapped and not self.retry(["cryptsetup", "close", self.plan.luks_name]):
            self.r.log(f"{self.plan.luks_name} is still in use; it is closed when the computer restarts.")

    def retry(self, cmd: list[str], attempts: int = 10, ignore: tuple[str, ...] = ()) -> bool:
        """Run cmd until it succeeds; True on success (or when the output says there is nothing to do)."""
        for attempt in range(attempts):
            try:
                self.r.run(cmd, quiet=True)
                return True
            except CommandError as exc:
                if any(text in exc.output for text in ignore):
                    return True
                if attempt + 1 < attempts:
                    time.sleep(0.5)
        return False
