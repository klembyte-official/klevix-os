# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Windows wrapper for build/container.sh (Docker Desktop with the WSL2 backend).
#   .\build\container.ps1 make iso

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$image = if ($env:KLEVIX_BUILD_IMAGE) { $env:KLEVIX_BUILD_IMAGE } else { 'klevix-build:trixie' }

docker build --quiet -t $image (Join-Path $root 'build/container') | Out-Null
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$envFlags = @()
foreach ($var in 'SOURCE_DATE_EPOCH', 'KLEVIX_GPG_PRIVATE_KEY', 'KLEVIX_GPG_PASSPHRASE', 'KLEVIX_DEBIAN_MIRROR', 'KLEVIX_ALLOW_DEV_SIGNATURE') {
    if (Test-Path "env:$var") { $envFlags += @('-e', $var) }
}

docker run --rm -it --privileged `
    -v "${root}:/src" `
    -v klevix-work:/var/tmp/klevix-build `
    @envFlags -w /src $image @args
exit $LASTEXITCODE
