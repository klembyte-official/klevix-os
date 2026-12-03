#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Build the Klevix ISO with live-build. Needs root (run through build/container.sh).
#
# One squashfs image is both the installer environment and the system that
# gets installed: the ISO boots it to a text console with the installer on
# tty1 (no live desktop); the installer unpacks the same image to disk.
#
# Environment:
#   KLEVIX_DEBIAN_MIRROR   Debian mirror (default deb.debian.org). For a
#                          bit-for-bit rebuild point it at a snapshot, e.g.
#                          http://snapshot.debian.org/archive/debian/20261201T000000Z/

set -euo pipefail
# shellcheck source=build/lib.sh
. "$(dirname "$0")/../lib.sh"
require_root "the ISO build"

mirror=${KLEVIX_DEBIAN_MIRROR:-http://deb.debian.org/debian/}
security_mirror=http://security.debian.org/debian-security/
lb_dir="$KLEVIX_WORK/live"
# Same filesystem as the build tree: live-build hard-links cached packages.
cache_dir="$KLEVIX_WORK/cache/live"
iso_src="$KLEVIX_ROOT/build/iso"

compgen -G "$KLEVIX_OUT/debs/*.deb" >/dev/null || die "no packages in out/debs (run make packages first)"

log "Preparing live-build tree in $lb_dir"
if [ -d "$lb_dir" ]; then
    (cd "$lb_dir" && lb clean --purge >/dev/null 2>&1) || true
fi
rm -rf "$lb_dir"
mkdir -p "$lb_dir" "$cache_dir"
cd "$lb_dir"

# Keep downloaded packages between builds (a docker volume in the container).
ln -s "$cache_dir" cache

append="boot=live components quiet"
append+=" live-config.hostname=klevix-installer live-config.username=klevix live-config.noautologin"
append+=" console=ttyS0,115200 console=tty0"
append+=" systemd.unit=multi-user.target klevix.installer"

lb config noauto \
    --mode debian \
    --system live \
    --distribution "$KLEVIX_DEBIAN" \
    --architectures amd64 \
    --archive-areas "main contrib non-free non-free-firmware" \
    --mirror-bootstrap "$mirror" \
    --mirror-chroot "$mirror" \
    --mirror-binary "$mirror" \
    --mirror-chroot-security "$security_mirror" \
    --mirror-binary-security "$security_mirror" \
    --security true \
    --updates true \
    --apt-recommends false \
    --apt-indices false \
    --cache true \
    --cache-packages true \
    --cache-stages none \
    --linux-packages linux-image \
    --linux-flavours amd64 \
    --firmware-chroot false \
    --firmware-binary false \
    --debian-installer none \
    --binary-images iso-hybrid \
    --bootloaders "grub-pc,grub-efi" \
    --uefi-secure-boot enable \
    --memtest none \
    --win32-loader false \
    --zsync false \
    --checksums sha256 \
    --chroot-squashfs-compression-type zstd \
    --chroot-squashfs-compression-level 19 \
    --initramfs live-boot \
    --bootappend-live "$append" \
    --bootappend-live-failsafe none \
    --iso-application "Klevix" \
    --iso-publisher "Klembyte; https://klevix.klembyte.com" \
    --iso-preparer "klevix-os build/iso/build.sh" \
    --iso-volume "KLEVIX ${KLEVIX_VERSION} ${KLEVIX_BUILD}" \
    --image-name "$KLEVIX_STEM" \
    >/dev/null

# Package lists: comments and blank lines are fine for live-build.
for list in "$KLEVIX_ROOT"/system/package-lists/*.list; do
    cp "$list" "config/package-lists/$(basename "$list" .list).list.chroot"
done

# Our own packages, installed from a temporary local repository.
mkdir -p config/packages.chroot
cp "$KLEVIX_OUT"/debs/*.deb config/packages.chroot/

# Files copied into the image.
mkdir -p config/includes.chroot/usr/share/klevix
cp "$KLEVIX_ROOT/system/package-lists/live.list" config/includes.chroot/usr/share/klevix/live-only.list
if [ -d "$iso_src/includes.chroot" ]; then
    cp -a "$iso_src/includes.chroot/." config/includes.chroot/
fi
if compgen -G "$iso_src/hooks/*.hook.chroot" >/dev/null; then
    cp "$iso_src"/hooks/*.hook.chroot config/hooks/normal/
fi

# Boot menu: live-build's templates with our menu and colours on top.
mkdir -p config/bootloaders
cp -a /usr/share/live/build/bootloaders/grub-pc config/bootloaders/
cp "$iso_src"/bootloader/grub.cfg "$iso_src"/bootloader/theme.cfg config/bootloaders/grub-pc/

log "Running live-build (this takes a while)"
started=$(date +%s)
lb build 2>&1 | tee "$KLEVIX_WORK/live-build.log" | grep -E '^(P:|E:|W:)' || true
iso="$lb_dir/${KLEVIX_STEM}-amd64.hybrid.iso"
[ -f "$iso" ] || iso=$(compgen -G "$lb_dir/*.iso" | head -n1 || true)
if [ -z "$iso" ] || [ ! -f "$iso" ]; then
    tail -n 60 "$KLEVIX_WORK/live-build.log" >&2
    die "live-build did not produce an ISO (log: $KLEVIX_WORK/live-build.log)"
fi

mkdir -p "$KLEVIX_OUT/iso"
out="$KLEVIX_OUT/iso/${KLEVIX_STEM}.iso"
cp "$iso" "$out"
cp "$KLEVIX_WORK/live-build.log" "$KLEVIX_OUT/iso/${KLEVIX_STEM}.build.log"
(cd "$KLEVIX_OUT/iso" && sha256sum "${KLEVIX_STEM}.iso" >"${KLEVIX_STEM}.iso.sha256")

size=$(stat -c %s "$out")
[ "$size" -lt $((2 * 1024 * 1024 * 1024)) ] || die "ISO is $size bytes: over the 2 GiB GitHub release asset limit"

log "ISO: $out ($((size / 1024 / 1024)) MiB, built in $(($(date +%s) - started)) s)"
