# Klevix installer

A keyboard-driven text installer in the style of the Ubuntu Server installer,
written in Python with Textual. It runs on tty1 of the ISO and is removed from
the installed system.

## Screens

1. Language, keyboard (US-International by default) and time zone
2. Network: DHCP, a static address, or no network; wifi when the machine has it
3. Disk: the whole disk, LUKS2 encryption on by default, an explicit "this erases
   the disk" confirmation. "Install next to Windows" and "Advanced" are shown as
   coming in the beta.
4. Account: name, user name, password, computer name (`klevix-xxxxxx`), SSH key
   or GitHub user name to import keys from
5. Options: lite mode, backports kernel, NVIDIA driver (only when an NVIDIA GPU is
   found), browser and app bundle
6. Summary, then the install with a progress bar

Keys: **F2** shows the install log, **F3** opens a root shell, **Esc** goes back.

## What it does

The ISO holds one squashfs image that is both the installer environment and the
system to install. The installer:

1. partitions the disk (GPT: BIOS boot, EFI system, `/boot`, root), encrypts the
   root partition with LUKS2 when asked, and creates Btrfs with the subvolumes
   `@`, `@home`, `@snapshots`, `@var_log`, `@cache` (and `@swap` on machines
   with 4 GB or less);
2. unpacks the image (`unsquashfs`);
3. writes fstab, crypttab, locale, keyboard, time zone, host name, network,
   the user, SSH (keys only), the firewall (SSH from the LAN only), snapper;
4. purges the installer-only packages (`/usr/share/klevix/live-only.list`) and
   restores the Klevix apt source, which the ISO build parks
   (`build/iso/hooks/0100-park-klevix-apt-source.hook.chroot`);
5. installs the optional browser, apps, NVIDIA driver and backports kernel when
   there is a network;
6. installs GRUB through Debian's signed shim (UEFI) or for BIOS, and an EFI
   entry labelled Klevix.

Layouts are strategies in `storage.py` (`WholeDiskLayout`, and the reserved
`DualBootLayout` and `ManualLayout`), so the beta adds dual-boot and manual
partitioning without touching the engine.

## Autoinstall

A YAML file answers every question. The installer looks for it, in this order:

1. `klevix.autoinstall=<path or http(s) URL>` on the kernel command line
2. `/klevix-autoinstall.yaml` on the installation medium
3. `klevix-autoinstall.yaml` at the top of any other disk or partition (FAT,
   exFAT, ext4 or ISO 9660), for example a USB stick

```yaml
version: 1
interactive: false        # true: open the UI with these answers filled in
locale: nl_NL.UTF-8
keyboard: {layout: us, variant: intl}
timezone: Europe/Amsterdam
network:
  mode: dhcp              # dhcp, static or offline
  # interface: enp1s0     # static only
  # address: 192.168.1.50/24
  # gateway: 192.168.1.1
  # dns: [1.1.1.1, 9.9.9.9]
  # wifi: {ssid: Home, password: secret}
disk:
  device: largest         # or /dev/nvme0n1
  encryption: {enabled: true, passphrase: "at least 8 characters"}
account:
  full_name: Luciano Klemann
  username: luciano
  password: "at least 6 characters"   # or password_hash: <crypt(3) hash>
  hostname: klevix-desk   # optional; default klevix-<random>
ssh:
  authorized_keys: ["ssh-ed25519 AAAA..."]
  github_users: [Lucky13-Infiniti]
options:
  lite: false
  backports_kernel: false
  nvidia: auto            # auto, yes or no
  browser: firefox        # firefox, brave, chromium or none
  bundle: minimal         # minimal or basic
kernel_args: []           # extra kernel parameters for the installed system
late_commands: []         # shell commands after the install; $TARGET is the
                          # new system, $KLEVIX_AUTOINSTALL_DIR the file's folder
finish: reboot            # reboot, poweroff or wait
```

Unattended installs report progress on the serial port as
`KLEVIX-INSTALL-START`, `KLEVIX-INSTALL-PROGRESS <percent> <step>`,
`KLEVIX-INSTALL-DONE seconds=<n>` or `KLEVIX-INSTALL-FAILED <reason>`.

## Development

```sh
pip install textual==2.1.2 pyyaml       # the versions Debian trixie ships
PYTHONPATH=src python3 -m unittest discover -s tests -t .
PYTHONPATH=src python3 -m klevix_installer --dry-run --log /tmp/klevix-installer.log
```

`--dry-run` runs every screen and the whole install against a demo machine
without touching any disk; the log shows each command it would run. The CI job
`install` installs the ISO unattended in QEMU, boots it, runs `klevix update`,
rolls back and boots again (`tests/install/autoinstall_vm.py`).
