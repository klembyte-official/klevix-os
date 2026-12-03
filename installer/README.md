# Installer

The Klevix text installer (phase 2): Python + Textual, keyboard-driven, with
YAML autoinstall. Packaged as `klevix-installer`; the placeholder launcher in
`packages/klevix-installer/` starts it on tty1 of the ISO.

On install it also restores `/etc/apt/sources.list.d/klevix.sources` from
`klevix.sources.parked` (the ISO build parks it; see
`build/iso/hooks/0100-park-klevix-apt-source.hook.chroot`).
