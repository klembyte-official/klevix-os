#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Write <iso>.sha256 and the detached, armored signature <iso>.sig for every
# ISO in out/iso/. Refuses to sign with a development key unless
# KLEVIX_ALLOW_DEV_SIGNATURE=1 (local testing only).

set -euo pipefail
# shellcheck source=build/lib.sh
. "$(dirname "$0")/../lib.sh"

if ! "$KLEVIX_ROOT/build/signing.sh" is-release-key; then
    [ "${KLEVIX_ALLOW_DEV_SIGNATURE:-0}" = 1 ] || die "no release signing key; refusing to sign"
    log "Signing with the DEVELOPMENT key"
fi

cd "$KLEVIX_OUT/iso"
compgen -G "*.iso" >/dev/null || die "no ISO in $KLEVIX_OUT/iso"
for iso in *.iso; do
    sha256sum "$iso" >"$iso.sha256"
    "$KLEVIX_ROOT/build/signing.sh" sign "$iso"
    log "Signed $iso"
done
