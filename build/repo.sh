#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Build the signed apt repository from out/debs/ into out/apt/.
#
# Layout (served from GitHub Pages of klevix-releases under /apt):
#   dists/<suite>/InRelease, Release, Release.gpg
#   dists/<suite>/main/binary-amd64/Packages{,.xz}
#   pool/main/<first letter>/<source>/<file>.deb
#
# apt resolves a package as <base>/<Filename>, so the .deb files must live
# next to the index on Pages. They are also attached to the GitHub Release.

set -euo pipefail
# shellcheck source=build/lib.sh
. "$(dirname "$0")/lib.sh"

debs="$KLEVIX_OUT/debs"
repo="${1:-$KLEVIX_OUT/apt}"
suite="$KLEVIX_DEBIAN"
component=main

compgen -G "$debs/*.deb" >/dev/null || die "no packages in $debs (run build/packages.sh)"
"$KLEVIX_ROOT/build/signing.sh" ensure-key

log "Building apt repository in $repo"
mkdir -p "$repo/pool/$component" "$repo/dists/$suite/$component/binary-amd64"

for deb in "$debs"/*.deb; do
    name=$(dpkg-deb -f "$deb" Package)
    source=$(dpkg-deb -f "$deb" Source)
    source=${source:-$name}
    source=${source%% *}
    dir="$repo/pool/$component/${source:0:1}/$source"
    mkdir -p "$dir"
    cp -f "$deb" "$dir/"
done

# Keep only the newest KLEVIX_POOL_KEEP versions of each package (0: all).
keep=${KLEVIX_POOL_KEEP:-0}
if [ "$keep" -gt 0 ]; then
    declare -A versions=()
    while IFS= read -r -d '' deb; do
        name=$(dpkg-deb -f "$deb" Package)
        versions[$name]+="$(dpkg-deb -f "$deb" Version) $deb"$'\n'
    done < <(find "$repo/pool" -name '*.deb' -print0)
    for name in "${!versions[@]}"; do
        # Debian version order (sort -V is close enough for Klevix versions).
        printf '%s' "${versions[$name]}" | sort -V -r -k1,1 | tail -n +"$((keep + 1))" |
            while read -r _ old; do
                log "Removing $(basename "$old") from the pool"
                rm -f "$old"
            done
    done
fi

cd "$repo"
apt-ftparchive packages "pool/$component" >"dists/$suite/$component/binary-amd64/Packages"
xz -9 -k -f "dists/$suite/$component/binary-amd64/Packages"

apt-ftparchive \
    -o "APT::FTPArchive::Release::Origin=Klevix" \
    -o "APT::FTPArchive::Release::Label=Klevix" \
    -o "APT::FTPArchive::Release::Suite=$suite" \
    -o "APT::FTPArchive::Release::Codename=$suite" \
    -o "APT::FTPArchive::Release::Architectures=amd64 all" \
    -o "APT::FTPArchive::Release::Components=$component" \
    -o "APT::FTPArchive::Release::Description=Klevix packages for Debian $suite" \
    release "dists/$suite" >"dists/$suite/Release.tmp"
mv "dists/$suite/Release.tmp" "dists/$suite/Release"

"$KLEVIX_ROOT/build/signing.sh" clearsign "dists/$suite/Release" "dists/$suite/InRelease"
"$KLEVIX_ROOT/build/signing.sh" detach "dists/$suite/Release" "dists/$suite/Release.gpg"
"$KLEVIX_ROOT/build/signing.sh" public-key >klevix-archive.asc

log "Repository ready: $(find pool -name '*.deb' | wc -l) packages"
