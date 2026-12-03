# Contributing

## Setup

```sh
git config core.hooksPath tools/git-hooks
```

The `commit-msg` hook strips tool-generated attribution lines from commit
messages.

## Branches

- `main`: released state; only release merges land here.
- `develop`: integration branch; feature branches merge here.
- `feature/<topic>`: one topic per branch.

## Commits

Conventional Commits (`feat:`, `fix:`, `perf:`, `refactor:`, `docs:`,
`build:`, `ci:`, `test:`, `chore:`), with an optional scope:
`feat(installer): add the network screen`. The changelog and the release notes
are generated from these messages, so write them for users.

## Authorship

Commits, pull requests, issues and releases are authored by the people who
make them. Messages carry no tool attribution: no `Co-Authored-By` trailers
for tools and no "Generated with" lines. CI rejects a branch whose history
contains them.

## Code style

- Shell: `shellcheck` clean, formatted with `shfmt -i 4 -ci`.
- Python: `ruff check` and `ruff format`.
- Qt / C++: `clang-format` (config added with the first app).
- Every source file starts with an SPDX header:
  `SPDX-License-Identifier: GPL-3.0-or-later` and `Copyright (C) 2026 Klembyte`.
- Comments say why, briefly.
- All user-visible text is English and goes through the toolkit's translation
  system (Qt `.ts`, gettext).

Run `make lint test` before pushing.

## Performance budget

A change that pushes idle RAM, boot time or install time over the budget in
`tests/budget/budget.json` does not merge. If a feature needs a daemon, make it
socket- or on-demand-activated.
