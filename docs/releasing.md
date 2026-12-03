# Packages, the apt repository and releases

## Where things live

Everything public lives in the repository `klembyte-official/klevix-releases`:

| What | Where |
| --- | --- |
| ISO, `.sha256`, `.sig` | GitHub Release assets, tag = version (`1.0-alpha1`) |
| `.deb` files of a release | GitHub Release assets, and the apt pool on GitHub Pages |
| Signed apt index | GitHub Pages: `https://klembyte-official.github.io/klevix-releases/apt/` |

apt downloads a package from `<repository URL>/<Filename>`, so a `.deb` must
sit next to the index on the same host. GitHub Pages cannot redirect to
release assets, so the pool is on Pages too. Our packages are small (themes,
scripts, Qt apps); GitHub Pages allows 100 MB per file and 1 GB per site.
Larger packages would need another host.

Installed systems use:

```
Types: deb
URIs: https://klembyte-official.github.io/klevix-releases/apt
Suites: trixie
Components: main
Signed-By: /usr/share/keyrings/klevix-archive-keyring.gpg
```

## One-time setup of klevix-releases

1. Create the public repository `klembyte-official/klevix-releases` with a
   README.
2. Create an orphan `gh-pages` branch with an empty `.nojekyll` file.
3. Settings → Pages → Deploy from branch `gh-pages`, folder `/`.
4. Create a fine-grained token limited to `klevix-releases` with
   Contents: read and write. Store it in `klevix-os` → Settings →
   Environments → `release` as `RELEASES_TOKEN`.
5. Add the repository variables `KLEVIX_GIT_NAME` and `KLEVIX_GIT_EMAIL`
   (author of the gh-pages commits).
6. Add the signing key secrets (`docs/signing-key.md`).

## Cut a release

1. Set `KLEVIX_VERSION` in `build/version.env` on `develop`, merge to `main`.
2. Tag the merge commit with exactly that version and push the tag:
   `git tag -s 1.0-alpha1 -m "Klevix 1.0-alpha1" && git push origin 1.0-alpha1`
3. The `release` workflow builds and signs the ISO, boots it in QEMU,
   generates the release notes from the commits since the previous tag, creates
   the GitHub Release (a pre-release when the version has a suffix) and
   updates the apt repository.

Versions with a `-` suffix (`1.0-alpha1`, `1.0-beta2`) are pre-releases.
The build stamp `YY.MM` comes from the tagged commit's date.

## Verify a download

```sh
sha256sum -c klevix-1.0-alpha1-26.12-amd64.iso.sha256
gpg --import klevix-archive.asc
gpg --verify klevix-1.0-alpha1-26.12-amd64.iso.sig klevix-1.0-alpha1-26.12-amd64.iso
```

The public key is also at `https://klembyte-official.github.io/klevix-releases/apt/klevix-archive.asc`.
