# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Windows sign-in for remote desktop: the PAM hook.

The Windows Remote Desktop client asks for a password only when the server
offers NLA, and against a server without it, it sends none (the connection
then ends right after it starts). NLA checks the password with NTLM, which
needs the NT hash of the user's password. Nobody wants a second password, so
this hook keeps the hash of the user's own one: PAM runs it after every
successful sign-in on this computer (login screen, unlocking, sudo; the
"Additional" block of common-auth, see /usr/share/pam-configs/
klevix-remote-desktop), with the password on stdin.

It only writes when remote desktop is on for that user, only as that user,
into ~/.local/share/krdpserver/klevix.sam (mode 0600), which the Klevix KRdp
reads. `klevix remote-desktop off` removes it. It never fails a sign-in: any
error is ignored.
"""

from __future__ import annotations

import json
import os
import pwd
import struct
import sys
from pathlib import Path

STATE = Path("/etc/klevix/remote-desktop.json")
SAM = ".local/share/krdpserver/klevix.sam"
KRDP_CONFIG = ".config/krdpserverrc"


def _md4(data: bytes) -> bytes:
    """MD4 (RFC 1320). hashlib often lacks it (OpenSSL 3 moved it to the legacy provider)."""

    def rotate(x: int, n: int) -> int:
        return ((x << n) | (x >> (32 - n))) & 0xFFFFFFFF

    length = len(data) * 8
    data += b"\x80" + b"\0" * ((55 - len(data)) % 64) + struct.pack("<Q", length)
    a, b, c, d = 0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476
    for offset in range(0, len(data), 64):
        x = struct.unpack("<16I", data[offset : offset + 64])
        aa, bb, cc, dd = a, b, c, d
        for i in range(16):
            f = (bb & cc) | (~bb & dd)
            aa, bb, cc, dd = (
                dd,
                rotate((aa + f + x[i]) & 0xFFFFFFFF, (3, 7, 11, 19)[i % 4]),
                bb,
                cc,
            )
        for i in range(16):
            k = (0, 4, 8, 12, 1, 5, 9, 13, 2, 6, 10, 14, 3, 7, 11, 15)[i]
            g = (bb & cc) | (bb & dd) | (cc & dd)
            aa, bb, cc, dd = (
                dd,
                rotate((aa + g + x[k] + 0x5A827999) & 0xFFFFFFFF, (3, 5, 9, 13)[i % 4]),
                bb,
                cc,
            )
        for i in range(16):
            k = (0, 8, 4, 12, 2, 10, 6, 14, 1, 9, 5, 13, 3, 11, 7, 15)[i]
            h = bb ^ cc ^ dd
            aa, bb, cc, dd = (
                dd,
                rotate((aa + h + x[k] + 0x6ED9EBA1) & 0xFFFFFFFF, (3, 9, 11, 15)[i % 4]),
                bb,
                cc,
            )
        a, b, c, d = (
            (a + aa) & 0xFFFFFFFF,
            (b + bb) & 0xFFFFFFFF,
            (c + cc) & 0xFFFFFFFF,
            (d + dd) & 0xFFFFFFFF,
        )
    return struct.pack("<4I", a, b, c, d)


def nt_hash(password: str) -> str:
    """The NT hash (MD4 of the UTF-16LE password), as NTLM uses it, in hex."""
    return _md4(password.encode("utf-16-le")).hex()


def sam_text(user: str, password: str) -> str:
    """The SAM lines the Klevix KRdp reads (WinPR format "user:::NTHASH:::").
    NTLMv2 ignores the case of the user name, WinPR's lookup does not: one
    line per common spelling. Matches storeOwnSam in the KRdp patch."""
    digest = nt_hash(password)
    names = []
    for name in (user, user.lower(), user.upper(), user[:1].upper() + user[1:].lower()):
        if name and name not in names:
            names.append(name)
    return "".join(f"{name}:::{digest}:::\n" for name in names)


def remote_desktop_on(user: str, home: Path) -> bool:
    """Whether remote desktop is on for this user: turned on with Klevix
    (state file) or with KDE's settings page (KRdp starts with the session)."""
    try:
        state = json.loads(STATE.read_text())
        if isinstance(state, dict) and state.get("user") in (None, user):
            return True
    except (OSError, ValueError):
        pass
    try:
        config = (home / KRDP_CONFIG).read_text(errors="replace")
    except OSError:
        return False
    return any(line.strip().replace(" ", "").lower() == "autostart=true" for line in config.splitlines())


def store(home: Path, text: str) -> bool:
    """Write the SAM file (as the current user, mode 0600, atomically). Returns
    whether it changed."""
    path = home / SAM
    try:
        if path.read_text() == text:
            return False
    except OSError:
        pass
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    temporary = path.with_name(path.name + ".new")
    temporary.unlink(missing_ok=True)
    fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "w") as handle:
        handle.write(text)
    os.replace(temporary, path)
    return True


def _drop_to(entry: pwd.struct_passwd) -> bool:
    """Become the user (when run as root by PAM). Never write as root in a home."""
    if os.geteuid() == entry.pw_uid:
        return True
    if os.geteuid() != 0:
        return False
    os.setgroups([])
    os.setgid(entry.pw_gid)
    os.setuid(entry.pw_uid)
    return os.geteuid() == entry.pw_uid


def run(environ: dict, password: bytes) -> int:
    if environ.get("PAM_TYPE", "auth") != "auth":
        return 0
    user = environ.get("PAM_USER", "")
    if not user:
        return 0
    entry = pwd.getpwnam(user)
    if entry.pw_uid == 0:
        return 0
    # pam_exec writes the password followed by a NUL.
    secret = password.split(b"\0", 1)[0].decode("utf-8")
    if not secret or not _drop_to(entry):
        return 0
    home = Path(entry.pw_dir)
    if not remote_desktop_on(user, home):
        return 0
    store(home, sam_text(user, secret))
    return 0


def main() -> int:
    try:
        return run(dict(os.environ), sys.stdin.buffer.read(4096))
    except Exception:  # a sign-in never fails because of this hook
        return 0


if __name__ == "__main__":
    sys.exit(main())
