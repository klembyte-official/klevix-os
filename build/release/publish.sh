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
# Usage: build/release/publish.sh [--prerelease | --apt-only]
#   --apt-only  only update the apt repository (CI does this on every push to
#               main, so installed systems receive package updates between
#               releases)

set -euo pipefail
# shellcheck source=build/lib.sh
. "$(dirname "$0")/../lib.sh"

prerelease=()
apt_only=false
case "${1:-}" in
    --prerelease) prerelease=(--prerelease) ;;
    --apt-only) apt_only=true ;;
    "") ;;
    *) die "unknown option $1" ;;
esac

repo="$KLEVIX_RELEASES_REPO"
tag="$KLEVIX_VERSION"
notes="$KLEVIX_OUT/release-notes.md"
iso="$KLEVIX_OUT/iso/$KLEVIX_STEM.iso"
title="Klevix $KLEVIX_VERSION $KLEVIX_CODENAME ($KLEVIX_BUILD)"

[ -n "${GH_TOKEN:-}" ] || die "GH_TOKEN is not set"
compgen -G "$KLEVIX_OUT/debs/*.deb" >/dev/null || die "no packages in $KLEVIX_OUT/debs"
"$KLEVIX_ROOT/build/signing.sh" is-release-key || die "refusing to publish a development build"

if [ "$apt_only" = false ]; then
    for f in "$iso" "$iso.sha256" "$iso.sig" "$notes"; do
        [ -f "$f" ] || die "missing $f"
    done
    log "Creating release $tag in $repo"
    if gh release view "$tag" --repo "$repo" >/dev/null 2>&1; then
        die "release $tag already exists in $repo"
    fi
    gh release create "$tag" --repo "$repo" --title "$title" --notes-file "$notes" \
        "${prerelease[@]}" \
        "$iso" "$iso.sha256" "$iso.sig" "$KLEVIX_OUT"/debs/*.deb
fi

log "Updating the apt repository on gh-pages"
pages="$KLEVIX_WORK/pages"
rm -rf "${pages:?}"
git clone --quiet --depth 1 --branch gh-pages "https://x-access-token:${GH_TOKEN}@github.com/$repo.git" "$pages" 2>/dev/null ||
    die "could not clone the gh-pages branch of $repo"
# Older versions stay in the pool so they remain installable for rollbacks,
# but only the newest KLEVIX_POOL_KEEP of each package: GitHub Pages sites
# are limited to 1 GB. The index is rebuilt over the pool (repo.sh).
mkdir -p "$pages/apt"
KLEVIX_POOL_KEEP=${KLEVIX_POOL_KEEP:-5} "$KLEVIX_ROOT/build/repo.sh" "$pages/apt"
touch "$pages/.nojekyll"
git -C "$pages" add -A
if git -C "$pages" diff --cached --quiet; then
    log "The apt repository is already up to date"
    exit 0
fi
name=${KLEVIX_GIT_NAME:-$(git -C "$KLEVIX_ROOT" config user.name)}
email=${KLEVIX_GIT_EMAIL:-$(git -C "$KLEVIX_ROOT" config user.email)}
# One commit without history: removed packages do not keep taking space in
# the repository.
git -C "$pages" checkout --quiet --orphan gh-pages-new
git -C "$pages" -c user.name="$name" -c user.email="$email" \
    commit --quiet -m "apt: $KLEVIX_DEB_VERSION"
git -C "$pages" push --quiet --force origin gh-pages-new:gh-pages

log "Published packages $KLEVIX_DEB_VERSION"
[ "$apt_only" = true ] || log "Published $title"
