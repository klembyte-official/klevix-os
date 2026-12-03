#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Fail if any commit reachable from the given revision (default HEAD) carries
# tool attribution in its message, author or committer. Used by CI on every push.

set -eu

rev="${1:-HEAD}"
pattern='claude|anthropic|co-authored-by|generated with'

bad=$(git log --format='%H%x09%an <%ae>%x09%cn <%ce>%x09%B%x1e' "$rev" |
    tr '\n' ' ' | tr '\036' '\n' |
    grep -i -E "$pattern" | cut -c1-12 || true)

if [ -n "$bad" ]; then
    echo "Commits with forbidden attribution (Claude, Anthropic, Co-Authored-By, Generated with):" >&2
    echo "$bad" >&2
    exit 1
fi

echo "Commit messages OK ($(git rev-list --count "$rev") commits checked)."
