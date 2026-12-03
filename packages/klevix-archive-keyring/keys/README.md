# Repository signing key

`klevix-archive.asc` is the public half of the Klevix archive key
(fingerprint `05BF 4AB8 CB7B 1434 C5C8  C617 0A6E 81BB 7729 DBB6`). It signs
the apt index and the ISO. See `docs/signing-key.md` for how it was made; the
private half is a GitHub Actions secret and never in this repository.

The `klevix-archive-keyring` package always ships this key, also when a local
build signs its own test repository with a development key.
