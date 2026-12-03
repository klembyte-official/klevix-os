#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Signing key handling for the apt repository and ISO checksums.
#
#   signing.sh ensure-key     make sure a public key exists for the keyring package
#   signing.sh sign <file>    write <file>.sig (detached, armored)
#   signing.sh clearsign <in> <out>
#
# Release builds import the private key from KLEVIX_GPG_PRIVATE_KEY (armored,
# a CI secret) and must match packages/klevix-archive-keyring/keys/klevix-archive.asc.
# Without it, a throwaway development key is generated once per work dir; such
# builds are flagged as development builds and cannot be published.

set -euo pipefail
# shellcheck source=build/lib.sh
. "$(dirname "$0")/lib.sh"

# The release key and the development key live in separate keyrings, so a
# development key left in a local work volume never signs a release build.
if [ -n "${KLEVIX_GPG_PRIVATE_KEY:-}" ]; then
    GNUPGHOME="$KLEVIX_WORK/gnupg-release"
else
    GNUPGHOME="$KLEVIX_WORK/gnupg-dev"
fi
export GNUPGHOME
committed_key="$KLEVIX_ROOT/packages/klevix-archive-keyring/keys/klevix-archive.asc"
dev_marker="$GNUPGHOME/development-key"
# Public half of whichever key signs this build; the keyring package ships it.
public_out="$KLEVIX_WORK/signing-key.asc"

gpg_batch() { gpg --batch --quiet --pinentry-mode loopback --passphrase "${KLEVIX_GPG_PASSPHRASE:-}" "$@"; }

init_home() {
    mkdir -p "$GNUPGHOME"
    chmod 700 "$GNUPGHOME"
}

have_secret() { gpg --batch --list-secret-keys --with-colons 2>/dev/null | grep -q '^sec'; }

fingerprint_of() {
    gpg --batch --with-colons --import-options show-only --import "$1" 2>/dev/null |
        awk -F: '/^fpr/ { print $10; exit }'
}

ensure_key() {
    init_home
    if [ -n "${KLEVIX_GPG_PRIVATE_KEY:-}" ] && ! have_secret; then
        log "Importing the release signing key"
        printf '%s\n' "$KLEVIX_GPG_PRIVATE_KEY" | gpg_batch --import
        rm -f "$dev_marker"
    fi

    if ! have_secret; then
        log "No release key available: generating a development signing key"
        gpg_batch --passphrase '' --quick-generate-key \
            "Klevix development key (not for release)" ed25519 sign 1y
        touch "$dev_marker"
    fi

    local fpr
    fpr=$(gpg --batch --list-secret-keys --with-colons | awk -F: '/^fpr/ { print $10; exit }')

    if [ -f "$dev_marker" ]; then
        # The keyring package of a dev build trusts the dev key; it is written to
        # the work copy only, never into the source tree.
        gpg --batch --armor --export "$fpr" >"$public_out"
    else
        [ -f "$committed_key" ] || die "release key present but $committed_key is not committed"
        [ "$(fingerprint_of "$committed_key")" = "$fpr" ] ||
            die "the release key does not match the committed public key"
        cp "$committed_key" "$public_out"
    fi
    echo "$fpr" >"$GNUPGHOME/fingerprint"
}

case "${1:-}" in
    ensure-key)
        ensure_key
        ;;
    public-key)
        ensure_key
        cat "$public_out"
        ;;
    is-release-key)
        ensure_key
        [ ! -f "$dev_marker" ]
        ;;
    sign)
        ensure_key
        gpg_batch --yes --armor --detach-sign --output "$2.sig" "$2"
        ;;
    clearsign)
        ensure_key
        gpg_batch --yes --clearsign --output "$3" "$2"
        ;;
    detach)
        ensure_key
        gpg_batch --yes --armor --detach-sign --output "$3" "$2"
        ;;
    *)
        die "usage: $0 ensure-key|public-key|is-release-key|sign <file>|clearsign <in> <out>|detach <in> <out>"
        ;;
esac
