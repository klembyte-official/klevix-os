# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""klevix: update, roll back and check a Klevix system."""

from __future__ import annotations

import argparse
import os
import re
import shutil
import sys
from datetime import UTC, datetime
from pathlib import Path

from . import doctor, firewall, migrate, privacy, remote_desktop, snapshots, theme
from .common import (
    EXIT_CONFIRM,
    EXIT_FAILED,
    EXIT_NOTHING,
    EXIT_OK,
    Failure,
    Output,
    capture,
    confirm,
    os_release,
    require_root,
    run,
)

APT_ENV = {"DEBIAN_FRONTEND": "noninteractive"}
APT_OPTS = [
    "-o", "Dpkg::Options::=--force-confdef",
    "-o", "Dpkg::Options::=--force-confold",
    "-o", "APT::Install-Recommends=false",
]  # fmt: skip
PENDING_FILE = Path("/var/lib/klevix/updates-pending")
UPDATES_CONF = Path("/etc/klevix/updates.conf")
UPDATE_MODES = ("notify", "auto")


def count_pending() -> int:
    """Package updates apt would install now (simulation only)."""
    return capture(["apt-get", "-s", "-q", *APT_OPTS, "full-upgrade"]).count("\nInst ")


def write_pending(count: int) -> None:
    PENDING_FILE.parent.mkdir(parents=True, exist_ok=True)
    PENDING_FILE.write_text(f"{count}\n")


def removed_klevix_packages(simulation: str) -> list[str]:
    """Klevix packages an `apt-get -s` run would remove."""
    removed = []
    for line in simulation.splitlines():
        fields = line.split()
        if len(fields) >= 2 and fields[0] == "Remv" and fields[1].startswith("klevix-"):
            removed.append(fields[1])
    return removed


def store_app_ids(homes: Path = Path("/home")) -> set[str]:
    """Apps installed from the Klevix store (listed by Klevix Center per user).

    They are updated only by Klevix Center, through a download checked
    against the SHA256 the Klevix store pinned, never from their own remote.
    """
    ids: set[str] = set()
    for listing in homes.glob("*/.local/share/klevix/store-apps"):
        try:
            for line in listing.read_text().splitlines():
                if re.fullmatch(r"[A-Za-z0-9_.-]+", line.strip()):
                    ids.add(line.strip())
        except OSError:
            continue
    return ids


def update_flatpaks(out: Output) -> None:
    """Update Flathub apps and runtimes, leaving Klevix store apps to Klevix Center."""
    skip = store_app_ids()
    if not skip:
        run(["flatpak", "update", "--noninteractive", "--system"], check=False)
        return
    listing = capture(["flatpak", "remote-ls", "--updates", "--system", "--columns=ref"])
    refs = []
    for line in listing.splitlines():
        ref = line.strip()
        parts = ref.split("/")
        if len(parts) >= 2 and parts[1] not in skip:
            refs.append(ref)
    if refs:
        run(["flatpak", "update", "--noninteractive", "--system", *refs], check=False)
    out.event(
        "info", f"{len(skip)} app(s) from the Klevix store are updated in Klevix Center (checked downloads)."
    )


def cmd_version(args, out: Output) -> int:
    rel = os_release()
    name = f"{rel.get('NAME', 'Klevix')} {rel.get('VERSION_ID', '')} {rel.get('KLEVIX_CODENAME', '')}".split()
    out.event(
        "version",
        f"{' '.join(name)} ({rel.get('BUILD_ID', '')})",
        version=rel.get("VERSION", ""),
        codename=rel.get("KLEVIX_CODENAME", ""),
        build=rel.get("BUILD_ID", ""),
    )
    return EXIT_OK


def read_update_mode(path: Path = UPDATES_CONF) -> str:
    """'notify' (the default) or 'auto' (install updates by themselves)."""
    try:
        for line in path.read_text().splitlines():
            key, _, value = line.partition("=")
            if key.strip() == "mode" and value.strip() in UPDATE_MODES:
                return value.strip()
    except OSError:
        pass
    return "notify"


def update_status() -> dict:
    """What Klevix Center and Settings show, readable without root."""
    pending, checked = -1, ""
    try:
        pending = int(PENDING_FILE.read_text().strip())
        stamp = datetime.fromtimestamp(PENDING_FILE.stat().st_mtime, tz=UTC)
        checked = stamp.isoformat(timespec="seconds")
    except (OSError, ValueError):
        pass
    return {
        "pending": pending,
        "checked": checked,
        "mode": read_update_mode(),
        "restart": Path("/run/reboot-required").exists(),
    }


def cmd_update(args, out: Output) -> int:
    if args.status:
        status = update_status()
        if status["pending"] < 0:
            text = "Not checked for updates yet."
        else:
            text = f"{status['pending']} update(s) available (mode: {status['mode']})."
        out.event("update-status", text, **status)
        return EXIT_OK
    require_root(sys.argv[1:])
    if args.mode:
        UPDATES_CONF.parent.mkdir(parents=True, exist_ok=True)
        UPDATES_CONF.write_text(
            f"# Klevix updates (klevix update --mode): notify or auto.\nmode={args.mode}\n"
        )
        text = (
            "Updates install automatically after a snapshot; Klevix never restarts on its own."
            if args.mode == "auto"
            else "Klevix checks daily and tells you when updates are ready."
        )
        out.event("done", text, mode=args.mode)
        return EXIT_OK
    if args.check or args.scheduled:
        run(["apt-get", "update", "-q"], env=APT_ENV, check=False, quiet=True)
        pending = count_pending()
        write_pending(pending)
        out.event("pending", f"{pending} package update(s) available", count=pending)
        flatpaks = 0
        if args.scheduled and shutil.which("flatpak"):
            listing = capture(["flatpak", "remote-ls", "--updates", "--system", "--columns=application"])
            flatpaks = len([line for line in listing.splitlines() if line.strip()])
        if not (args.scheduled and read_update_mode() == "auto" and (pending or flatpaks)):
            return EXIT_OK
        out.step("Installing updates automatically (mode: auto)")
    pre = None
    if snapshots.available():
        out.step("Taking a snapshot of the system")
        pre = snapshots.create("klevix update", kind="pre")
        out.event(
            "snapshot", f"Snapshot {pre} taken. Undo this update with: klevix rollback {pre}", number=pre
        )
    else:
        out.event("warning", "Snapshots are not set up on this system; updating without one.")

    out.step("Finishing any interrupted package changes")
    run(["dpkg", "--configure", "-a"], env=APT_ENV)
    out.step("Checking for updates")
    run(["apt-get", "update", "-q"], env=APT_ENV, check=False)
    simulation = capture(["apt-get", "-s", "-q", *APT_OPTS, "full-upgrade"])
    pending = simulation.count("\nInst ")
    out.event("pending", f"{pending} package update(s)", count=pending)
    removed = removed_klevix_packages(simulation)
    if removed:
        # Never let an update take the Klevix system apart (for example when a
        # Debian update and a Klevix package briefly disagree on versions).
        raise Failure(
            "this update would remove " + ", ".join(removed) + "; nothing was changed. "
            "Try again later, when the Klevix packages have caught up."
        )
    if pending:
        out.step("Installing updates")
        run(["apt-get", "full-upgrade", "-y", "-q", *APT_OPTS], env=APT_ENV)
        run(["apt-get", "autoremove", "--purge", "-y", "-q"], env=APT_ENV)
    if shutil.which("flatpak"):
        out.step("Updating apps (Flatpak)")
        update_flatpaks(out)
    if pre is not None:
        snapshots.create("klevix update", kind="post", pre_number=pre)
    write_pending(0)

    if Path("/run/reboot-required").exists():
        out.event(
            "restart", "Restart when it suits you to use the new kernel or system libraries.", needed=True
        )
    out.event("done", "Klevix is up to date.")
    return EXIT_OK


def cmd_rollback(args, out: Output) -> int:
    if not snapshots.available():
        raise Failure("snapshots are not set up on this system")
    if args.number is None:
        snaps = snapshots.list_snapshots()
        if out.json:
            for s in snaps:
                out.event("snapshot", number=s.number, type=s.kind, date=s.date, description=s.description)
            return EXIT_OK
        if not snaps:
            print("No snapshots yet. 'klevix update' takes one before every update.")
            return EXIT_NOTHING
        print(f"{'#':>4}  {'Date':<26} {'Type':<7} Description")
        for s in snaps:
            print(f"{s.number:>4}  {s.date:<26} {s.kind:<7} {s.description}")
        print(
            "\nRoll back with: klevix rollback <number>   (the 'pre' snapshot is the state before an update)"
        )
        return EXIT_OK

    require_root(sys.argv[1:])
    question = (
        f"Make snapshot {args.number} the system from the next start? Your files in /home are not changed; "
        "the current system is kept so you can undo this."
    )
    if not confirm(out, question, args.yes):
        return EXIT_CONFIRM
    kept = snapshots.rollback(args.number)
    out.event(
        "done",
        f"Done. Restart to use snapshot {args.number}. The previous system is kept as {kept}.",
        kept=kept,
        restart=True,
    )
    return EXIT_OK


def cmd_install(args, out: Output) -> int:
    require_root(sys.argv[1:])
    name = args.name
    apt_candidate = capture(["apt-cache", "policy", name])
    has_apt = "Candidate:" in apt_candidate and "Candidate: (none)" not in apt_candidate
    is_flatpak_id = name.count(".") >= 2
    if has_apt and not is_flatpak_id:
        source = "apt"
    elif shutil.which("flatpak"):
        source = "flatpak"
    else:
        raise Failure(f"no package called '{name}' (Flatpak apps need the desktop, which arrives later)")

    if not confirm(
        out, f"Install {name} from {'Debian/Klevix' if source == 'apt' else 'Flathub'}?", args.yes
    ):
        return EXIT_CONFIRM
    if snapshots.available():
        number = snapshots.create(f"klevix install {name}")
        out.event("snapshot", f"Snapshot {number} taken.", number=number)
    if source == "apt":
        run(["apt-get", "install", "-y", "-q", *APT_OPTS, name], env=APT_ENV)
    else:
        run(["flatpak", "install", "--noninteractive", "--system", "flathub", name])
    out.event("done", f"{name} is installed.", source=source)
    return EXIT_OK


# Klevix profile names and the power-profiles-daemon profiles behind them.
PROFILES = {"gaming": "performance", "efficient": "balanced", "quiet": "power-saver"}


def cmd_profile(args, out: Output) -> int:
    if not shutil.which("powerprofilesctl"):
        raise Failure("power profiles are not available on this system (power-profiles-daemon is missing)")
    if args.name is None:
        current = capture(["powerprofilesctl", "get"]).strip()
        name = next((k for k, v in PROFILES.items() if v == current), current)
        auto = not Path("/etc/klevix/profile-manual").exists()
        out.event("profile", f"{name}{' (automatic)' if auto else ''}", profile=name, automatic=auto)
        return EXIT_OK
    if args.name == "auto":
        # Works without root (the game mode tile): only a manual choice made
        # with sudo leaves a marker that needs root to remove.
        marker = Path("/etc/klevix/profile-manual")
        if marker.exists():
            if os.geteuid() != 0:
                raise Failure("the profile was fixed with sudo; run 'sudo klevix profile auto'")
            marker.unlink()
        run(["powerprofilesctl", "set", "balanced"])
        out.event("done", "Power profile: automatic (gaming while a game runs, efficient otherwise).")
        return EXIT_OK
    run(["powerprofilesctl", "set", PROFILES[args.name]])
    if os.geteuid() == 0:
        Path("/etc/klevix").mkdir(exist_ok=True)
        Path("/etc/klevix/profile-manual").write_text(args.name + "\n")
    out.event("done", f"Power profile: {args.name}.", profile=args.name)
    return EXIT_OK


def cmd_doctor(args, out: Output) -> int:
    report = doctor.collect()
    if out.json:
        out.event("doctor", **report)
    else:
        print(doctor.render(report))
    return EXIT_OK


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="klevix", description="Keep Klevix up to date and healthy.")
    parser.add_argument("--json", action="store_true", help="machine-readable output (JSON lines)")
    sub = parser.add_subparsers(dest="command", metavar="command")

    sub.add_parser("version", help="show the Klevix version").set_defaults(func=cmd_version)
    p = sub.add_parser("update", help="take a snapshot, then update the system and apps")
    what = p.add_mutually_exclusive_group()
    what.add_argument("--check", action="store_true", help="only count the available updates")
    what.add_argument("--status", action="store_true", help="show the last check, without root")
    what.add_argument(
        "--mode", choices=UPDATE_MODES, help="notify (default) or install updates automatically"
    )
    what.add_argument("--scheduled", action="store_true", help=argparse.SUPPRESS)  # the daily timer
    p.set_defaults(func=cmd_update)
    p = sub.add_parser("privacy", help="telemetry and crash reports (both off unless you opt in)")
    p.add_argument("--telemetry", choices=["on", "off"])
    p.add_argument("--crash-reports", choices=["on", "off"])
    p.add_argument("--send", action="store_true", help=argparse.SUPPRESS)  # the daily timer
    p.set_defaults(func=privacy.command)
    p = sub.add_parser("firewall", help="firewall status, and SSH (local network, keys only) on or off")
    p.add_argument("--ssh", choices=["on", "off"])
    p.set_defaults(func=firewall.command)
    p = sub.add_parser("theme", help="dark or light, accent colour, lite mode")
    mode = p.add_mutually_exclusive_group()
    mode.add_argument(
        "--dark", dest="mode", action="store_const", const="dark", help="dark mode (the default)"
    )
    mode.add_argument("--light", dest="mode", action="store_const", const="light", help="light mode")
    p.add_argument("--accent", metavar="#RRGGBB", help="accent colour, or 'default' for Spark Orange")
    p.add_argument("--lite", choices=["on", "off"], help="lite mode: no blur or animations")
    p.set_defaults(func=theme.command, mode=None)
    p = sub.add_parser("remote-desktop", help="remote desktop (RDP): on, off, status or log")
    p.add_argument("state", choices=["on", "off", "status", "log"])
    p.add_argument(
        "--allow",
        metavar="ADDRESS",
        action="append",
        default=[],
        help="also allow this internet address or range (repeatable); the local network is always allowed",
    )
    p.add_argument(
        "--headless",
        action="store_true",
        help="start your desktop at boot and lock it, for computers without a screen (VMs)",
    )
    p.set_defaults(func=remote_desktop.command)
    p = sub.add_parser("rollback", help="list snapshots, or go back to one")
    p.add_argument("number", nargs="?", type=int, help="snapshot to go back to")
    p.add_argument("-y", "--yes", action="store_true", help="do not ask for confirmation")
    p.set_defaults(func=cmd_rollback)
    p = sub.add_parser("install", help="install an app (apt or Flatpak)")
    p.add_argument("name")
    p.add_argument("-y", "--yes", action="store_true", help="do not ask for confirmation")
    p.set_defaults(func=cmd_install)
    p = sub.add_parser("profile", help="show or set the power profile")
    p.add_argument("name", nargs="?", choices=[*PROFILES, "auto"], help="gaming, efficient, quiet or auto")
    p.set_defaults(func=cmd_profile)
    migrate.add_parser(sub)
    sub.add_parser("doctor", help="a short system report to paste into a bug report").set_defaults(
        func=cmd_doctor
    )

    args = parser.parse_args(argv)
    if not args.command:
        parser.print_help()
        return EXIT_OK
    out = Output(args.json)
    try:
        return args.func(args, out)
    except Failure as exc:
        out.error(str(exc))
        return EXIT_FAILED
    except KeyboardInterrupt:
        out.error("stopped")
        return EXIT_FAILED


if __name__ == "__main__":
    os.environ.setdefault("LC_ALL", "C.UTF-8")
    sys.exit(main())
