# Repository signing key

`klevix-archive.asc` is the public half of the Klevix archive key. It signs the
apt index and the ISO checksums. See `docs/signing-key.md` for how it is made
and where the private half lives (never in this repository).

Until the release key is committed, local builds generate a throwaway
development key and put its public half here at build time; such builds are
marked as development builds and are never published.
