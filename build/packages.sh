#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Build every package under packages/ into out/debs/.
# Usage: build/packages.sh [package...]

set -euo pipefail
# shellcheck source=build/lib.sh
. "$(dirname "$0")/lib.sh"

# The keyring package needs the public key; ensure one exists (release or dev).
"$KLEVIX_ROOT/build/signing.sh" ensure-key

dest="$KLEVIX_OUT/debs"
src_root="$KLEVIX_WORK/pkgsrc"
mkdir -p "$dest"
rm -rf "$src_root"
mkdir -p "$src_root"

if [ $# -gt 0 ]; then
    packages=("$@")
else
    mapfile -t packages < <(find "$KLEVIX_ROOT/packages" -mindepth 2 -maxdepth 2 \
        -name debian -type d -printf '%h\n' | xargs -n1 basename | sort)
fi

fix_modes() {
    # Bind mounts from Windows report every file as executable, and debhelper
    # runs executable config files (debian/install) as scripts. Take the modes
    # git recorded instead.
    local pkg="$1" dir="$2"
    find "$dir" -type f -exec chmod 0644 {} +
    chmod 0755 "$dir/debian/rules"
    git -C "$KLEVIX_ROOT" ls-files -s -- "packages/$pkg" 2>/dev/null |
        awk '$1 == "100755" { sub(/^[^\t]*\t/, ""); print }' |
        while read -r path; do
            chmod 0755 "$dir/${path#"packages/$pkg/"}"
        done
    # Not committed yet (first build): fall back to the known executables.
    for f in prepare files/usr/libexec/klevix/* files/usr/bin/*; do
        [ -f "$dir/$f" ] && [ -z "$(git -C "$KLEVIX_ROOT" ls-files -- "packages/$pkg/$f" 2>/dev/null)" ] &&
            chmod 0755 "$dir/$f"
    done
    return 0
}

render() {
    # Substitute @KLEVIX_*@ placeholders in every text file of a package copy.
    local dir="$1"
    { grep -rlI '@KLEVIX_' "$dir" || true; } | while read -r f; do
        sed -i \
            -e "s|@KLEVIX_VERSION@|$KLEVIX_VERSION|g" \
            -e "s|@KLEVIX_CODENAME@|$KLEVIX_CODENAME|g" \
            -e "s|@KLEVIX_BUILD@|$KLEVIX_BUILD|g" \
            -e "s|@KLEVIX_DEBIAN@|$KLEVIX_DEBIAN|g" \
            -e "s|@KLEVIX_APT_URL@|$KLEVIX_APT_URL|g" \
            "$f"
    done
}

for pkg in "${packages[@]}"; do
    [ -d "$KLEVIX_ROOT/packages/$pkg/debian" ] || die "no such package: $pkg"
    log "Building $pkg $KLEVIX_DEB_VERSION"
    work="$src_root/$pkg"
    cp -a "$KLEVIX_ROOT/packages/$pkg" "$work"
    fix_modes "$pkg" "$work"
    # A source package can build several binary packages (klevix-apps).
    binaries=$(sed -n "s/^Package: *//p" "$work/debian/control")
    for binary in $binaries; do rm -f "$dest/${binary}"_*.deb; done

    if [ -x "$work/prepare" ]; then
        (cd "$work" && ./prepare)
    fi
    render "$work"

    # A rebuilt Debian package (krdp) keeps Debian's version with +klevix
    # added, so it is newer than Debian's and replaces it on update.
    version=$KLEVIX_DEB_VERSION
    if [ -f "$work/debian/upstream-version" ]; then
        version="$(cat "$work/debian/upstream-version")+klevix$KLEVIX_DEB_VERSION"
    fi
    cat >"$work/debian/changelog" <<EOF
$pkg ($version) $KLEVIX_DEBIAN; urgency=medium

  * Klevix $KLEVIX_VERSION ($KLEVIX_BUILD).

 -- Klembyte <hello@klembyte.com>  $(date -u -R -d "@$SOURCE_DATE_EPOCH")
EOF

    # Compiled packages (the apps, the KWin effect) need their Build-Depends
    # in the build container; install what is missing.
    if ! (cd "$work" && dpkg-checkbuilddeps >/dev/null 2>&1); then
        require_root "installing build dependencies for $pkg"
        log "Installing build dependencies for $pkg"
        if [ -z "${KLEVIX_APT_UPDATED:-}" ]; then
            apt-get update -qq >/dev/null
            KLEVIX_APT_UPDATED=1
        fi
        (cd "$work" && DEBIAN_FRONTEND=noninteractive apt-get build-dep -y -qq --no-install-recommends ./ >/dev/null) ||
            die "could not install the build dependencies of $pkg"
    fi

    (cd "$work" && dpkg-buildpackage --build=binary --no-sign -rfakeroot >"$work.log" 2>&1) || {
        tail -n 40 "$work.log" >&2
        die "$pkg failed to build (full log: $work.log)"
    }
    for binary in $binaries; do
        mv "$src_root/${binary}"_*.deb "$dest/"
    done
    rm -f "$src_root"/*-dbgsym_*.deb
done

# Pinned third-party packages, only when building the whole set.
if [ $# -eq 0 ]; then
    cache="$KLEVIX_WORK/cache/third-party"
    mkdir -p "$cache"
    while read -r file url sha256; do
        case "$file" in "" | "#"*) continue ;; esac
        if [ ! -f "$cache/$file" ]; then
            log "Fetching $file"
            curl -fsSL -o "$cache/$file.tmp" "$url"
            mv "$cache/$file.tmp" "$cache/$file"
        fi
        echo "$sha256  $cache/$file" | sha256sum -c --quiet || die "$file does not match its pinned checksum"
        cp "$cache/$file" "$dest/"
    done <"$KLEVIX_ROOT/build/third-party.list"
fi

log "Packages in $dest:"
ls -1 "$dest" >&2
