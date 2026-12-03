# The Klevix archive key

One OpenPGP key signs the apt repository index (`InRelease`, `Release.gpg`)
and the ISO (`<iso>.sig`). Its public half is committed at
`packages/klevix-archive-keyring/keys/klevix-archive.asc` and ships in the
`klevix-archive-keyring` package. The private half never enters this
repository, a build log or a container image.

## Create the key

Do this once, on a trusted machine (WSL2 is fine), with an empty, temporary
GnuPG home:

```sh
export GNUPGHOME=$(mktemp -d)
gpg --quick-generate-key "Klevix Archive Signing Key <hello@klembyte.com>" ed25519 sign 3y
gpg --list-secret-keys --with-colons | awk -F: '/^fpr/ { print $10; exit }'   # fingerprint
```

Choose a strong passphrase when asked.

Export both halves:

```sh
FPR=<fingerprint>
gpg --armor --export "$FPR" > klevix-archive.asc
gpg --armor --export-secret-keys "$FPR" > klevix-archive-private.asc
gpg --output klevix-archive-revoke.asc --gen-revoke "$FPR"
```

## Store it

1. Commit `klevix-archive.asc` to `packages/klevix-archive-keyring/keys/`.
2. In GitHub, repository `klevix-os` → Settings → Environments → `release`,
   add the secrets:
   - `KLEVIX_GPG_PRIVATE_KEY`: the full content of `klevix-archive-private.asc`
   - `KLEVIX_GPG_PASSPHRASE`: the passphrase
3. Keep `klevix-archive-private.asc` and `klevix-archive-revoke.asc` offline
   (password manager or an encrypted USB stick), then delete the temporary
   GnuPG home: `rm -rf "$GNUPGHOME"`.

The build refuses to run if the imported private key does not match the
committed public key, and the publish step refuses development keys.

## Rotate

Generate a new key, ship both public keys in `klevix-archive-keyring` for one
release, switch the secrets, then drop the old key in the next release.
Installed systems pick up the new key through the keyring package before the
index is signed with it.

## Local testing with a dev key

Without `KLEVIX_GPG_PRIVATE_KEY`, `build/signing.sh` creates a development key
in the `klevix-work` volume. ISOs built that way trust only that key; they are
for VMs, never for publishing. `KLEVIX_ALLOW_DEV_SIGNATURE=1 make release-assets`
signs with it for testing the release steps.
