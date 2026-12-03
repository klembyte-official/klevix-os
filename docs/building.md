# Building Klevix

Everything builds inside one Debian trixie container (`build/container/Dockerfile`).
CI uses the same container, so a local build matches a CI build.

## Requirements

- Docker (Linux), or Docker Desktop with the WSL2 backend (Windows, macOS).
- About 15 GB free in Docker's disk image for the work volume and package cache.
- An internet connection to a Debian mirror.

The container runs `--privileged`: live-build mounts `/proc` and `/dev` inside
the chroot it builds.

## Build

Linux, WSL2 or Git Bash:

```sh
build/container.sh make iso
```

PowerShell:

```powershell
.\build\container.ps1 make iso
```

Output:

| Path | Contents |
| --- | --- |
| `out/debs/` | Klevix `.deb` packages |
| `out/iso/klevix-<version>-<YY.MM>-amd64.iso` | Hybrid ISO, boots on BIOS and UEFI (Secure Boot via Debian's signed shim) |
| `out/iso/*.sha256` | Checksum |
| `out/iso/*.build.log` | Full live-build log |

Other targets: `make help`. A first build downloads about 1 GB of Debian
packages; later builds reuse the cache in the `klevix-work` volume.

## Where the work happens

The source tree is bind-mounted at `/src`. Scratch work (the live-build tree,
the package cache, the development GPG home) lives in the Docker volume
`klevix-work`, mounted at `/var/tmp/klevix-build`. live-build cannot build a
chroot on a Windows bind mount, and the volume is much faster.

Start over:

```sh
docker volume rm klevix-work
```

## Windows notes

- Clone with Git for Windows; `.gitattributes` forces LF line endings, which
  the shell scripts and Debian packaging need.
- Windows bind mounts report every file as executable. `build/packages.sh`
  restores the modes recorded in git before building a package.
- WSL2 alternative: clone inside the WSL2 filesystem (`~/klevix-os`) and run
  `build/container.sh` from a WSL2 shell; Docker Desktop's WSL integration
  must be on for that distribution.

## Reproducibility

- `SOURCE_DATE_EPOCH` defaults to the last commit's time and drives every
  timestamp, the build stamp (`YY.MM`) and the Debian changelogs.
- `KLEVIX_DEBIAN_MIRROR` selects the Debian mirror. For a bit-for-bit
  rebuild of an older build, point it at a snapshot, for example
  `http://snapshot.debian.org/archive/debian/20261201T000000Z/`.

## Signing

Without the release key, the build generates a throwaway development key
and signs with it; such ISOs and repositories are refused by the publish
step. See `docs/signing-key.md`.
