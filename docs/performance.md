# Performance budget

The budget is a release gate, measured on every build in CI:

| Metric | Limit | Definition |
| --- | --- | --- |
| Idle RAM | < 600 MB | `MemTotal - MemAvailable`, 30 s after the desktop process (plasmashell) started and systemd finished starting units |
| Boot to desktop | < 5 s on NVMe | Kernel start to the start of the desktop process. Firmware and boot loader time are reported separately: they belong to the machine, not to Klevix |
| Install time | < 10 min | Start of the unattended install to the reboot prompt |

Lite mode (chosen in the installer) must meet the same limits and run on a
4 GB RAM machine with an HDD.

Limits live in `tests/budget/budget.json`. Changing them needs an explicit
decision, not a CI tweak.

## How it is measured

1. CI builds the ISO and installs it unattended into a fresh QEMU disk, with
   a test user that logs in automatically and the probe from
   `tests/budget/guest/` (test machines only).
2. `tests/budget/run_budget.py` boots that disk with 4 GB RAM under UEFI.
3. The probe waits for the desktop, lets it settle, and prints a
   `KLEVIX-BUDGET-RESULT` JSON line on the serial console with the memory
   figures, `systemd-analyze time`, the running services with their memory
   and the largest processes. Then it powers off.
4. The harness compares the figures with the limits, writes
   `out/test/budget.{json,md}`, adds the table to the job summary and fails
   the job when a limit is exceeded.

CI runners are VMs: their boot time is indicative, not an NVMe figure.
Real-hardware runs are recorded by hand in `docs/measurements.md`.

## Rules for new services

- Nothing runs at idle that is not needed at idle. Prefer socket, D-Bus or
  path activation; Docker, Podman and dev tools start only when used.
- A new always-on daemon needs a line in the table below with its measured
  cost.

| Service | Why it runs at idle | Memory |
| --- | --- | --- |
| (filled in by phase 3) | | |

## Off by default

These Plasma helpers do not run unless switched on, to save memory:

| Helper | What it does | Switch on |
| --- | --- | --- |
| xembedsniproxy | tray icons of old X11 programs (XEmbed) | `sudo touch /etc/klevix/legacy-tray-icons`, then sign in again |
| gmenudbusmenuproxy | app menus for the Global Menu widget | `sudo touch /etc/klevix/global-menu`, then sign in again |
| Baloo content indexing | searching inside files (file names are indexed) | System Settings > Search |

## KWin effects and scripts

Added effects must cost next to nothing at idle and are off in lite mode.

| Effect or script | Idle cost | Lite mode |
| --- | --- | --- |
| Rounded corners (`kwin4_effect_shapecorners`) | One shader pass per window repaint, no timers; no transition between active and inactive windows | Off |
| Snap layouts (`klevix-snap-layouts`, Meta+Z) | One global shortcut; the picker is created when opened and destroyed when closed | On, no animations |
