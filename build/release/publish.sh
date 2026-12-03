#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Publish a release to the public klevix-releases repository:
#   1. a GitHub Release tagged with the version, holding the ISO, its .sha256,
#      its .sig, the .deb files and the release notes;
#   2. the signed apt repository on the gh-pages branch, under /apt.
#
# Needs: GH_TOKEN with write access to klevix-releases (contents),
# out/iso (signed), out/debs, out/release-notes.md. Runs in the build container
# (apt-ftparchive). Commits to gh-pages use KLEVIX_GIT_NAME/KLEVIX_GIT_EMAIL.
# Usage: build/release/publish.sh [--prerelease]

set -euo pipefail
# shellcheck source=build/lib.sh
. "$(dirname "$0")/../lib.sh"

prerelease=()
[ "${1:-}" = --prerelease ] && prerelease=(--prerelease)

repo="$KLEVIX_RELEASES_REPO"
tag="$KLEVIX_VERSION"
notes="$KLEVIX_OUT/release-notes.md"
iso="$KLEVIX_OUT/iso/$KLEVIX_STEM.iso"

for f in "$iso" "$iso.sha256" "$iso.sig" "$notes"; do
    [ -f "$f" ] || die "missing $f"
done
"$KLEVIX_ROOT/build/signing.sh" is-release-key || die "refusing to publish a development build"

title="Klevix $KLEVIX_VERSION $KLEVIX_CODENAME ($KLEVIX_BUILD)"
log "Creating release $tag in $repo"
if gh release view "$tag" --repo "$repo" >/dev/null 2>&1; then
    die "release $tag already exists in $repo"
fi
gh release create "$tag" --repo "$repo" --title "$title" --notes-file "$notes" \
    "${prerelease[@]}" \
    "$iso" "$iso.sha256" "$iso.sig" "$KLEVIX_OUT"/debs/*.deb

log "Updating the apt repository on gh-pages"
pages="$KLEVIX_WORK/pages"
rm -rf "$pages"
git clone --quiet --depth 1 --branch gh-pages "https://x-access-token:${GH_TOKEN}@github.com/$repo.git" "$pages" 2>/dev/null ||
    die "could not clone the gh-pages branch of $repo"
# The pool only grows, so older versions stay installable for rollbacks; the
# index is rebuilt over the whole pool.
mkdir -p "$pages/apt"
"$KLEVIX_ROOT/build/repo.sh" "$pages/apt"
touch "$pages/.nojekyll"
git -C "$pages" add -A
name=${KLEVIX_GIT_NAME:-$(git -C "$KLEVIX_ROOT" config user.name)}
email=${KLEVIX_GIT_EMAIL:-$(git -C "$KLEVIX_ROOT" config user.email)}
git -C "$pages" -c user.name="$name" -c user.email="$email" \
    commit --quiet -m "release: $KLEVIX_VERSION ($KLEVIX_BUILD)"
git -C "$pages" push --quiet origin gh-pages

log "Published $title"
