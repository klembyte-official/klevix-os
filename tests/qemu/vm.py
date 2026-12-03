# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Start QEMU and watch its serial console for marker lines."""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import tempfile
import time
from dataclasses import dataclass, field
from pathlib import Path

OVMF_CODE_CANDIDATES = (
    "/usr/share/OVMF/OVMF_CODE_4M.secboot.fd",
    "/usr/share/OVMF/OVMF_CODE_4M.fd",
    "/usr/share/OVMF/OVMF_CODE.fd",
    "/usr/share/edk2/ovmf/OVMF_CODE.fd",
)
OVMF_VARS_CANDIDATES = {
    "/usr/share/OVMF/OVMF_CODE_4M.secboot.fd": "/usr/share/OVMF/OVMF_VARS_4M.ms.fd",
    "/usr/share/OVMF/OVMF_CODE_4M.fd": "/usr/share/OVMF/OVMF_VARS_4M.fd",
    "/usr/share/OVMF/OVMF_CODE.fd": "/usr/share/OVMF/OVMF_VARS.fd",
    "/usr/share/edk2/ovmf/OVMF_CODE.fd": "/usr/share/edk2/ovmf/OVMF_VARS.fd",
}


class VMError(RuntimeError):
    pass


@dataclass
class VMConfig:
    firmware: str = "uefi"  # "uefi", "uefi-secureboot" or "bios"
    memory_mb: int = 4096
    cpus: int = 2
    iso: Path | None = None
    disks: list[Path] = field(default_factory=list)
    extra_args: list[str] = field(default_factory=list)


def kvm_available() -> bool:
    return os.access("/dev/kvm", os.R_OK | os.W_OK)


def find_ovmf(secure_boot: bool) -> tuple[str, str]:
    for code in OVMF_CODE_CANDIDATES:
        if ("secboot" in code) != secure_boot:
            continue
        variables = OVMF_VARS_CANDIDATES[code]
        if os.path.exists(code) and os.path.exists(variables):
            return code, variables
    raise VMError("OVMF firmware not found (install the ovmf package)")


def build_command(cfg: VMConfig, serial_log: Path, workdir: Path) -> list[str]:
    qemu = shutil.which("qemu-system-x86_64")
    if not qemu:
        raise VMError("qemu-system-x86_64 not found")

    cmd = [qemu, "-nographic", "-no-reboot"]
    if kvm_available():
        cmd += ["-enable-kvm", "-cpu", "host"]
    else:
        cmd += ["-cpu", "max"]
    machine = "q35,smm=on" if cfg.firmware == "uefi-secureboot" else "q35"
    cmd += ["-machine", machine, "-m", str(cfg.memory_mb), "-smp", str(cfg.cpus)]
    cmd += ["-serial", f"file:{serial_log}", "-monitor", "none"]
    cmd += ["-netdev", "user,id=net0", "-device", "virtio-net-pci,netdev=net0"]

    if cfg.firmware.startswith("uefi"):
        secure = cfg.firmware == "uefi-secureboot"
        code, template = find_ovmf(secure)
        variables = workdir / "OVMF_VARS.fd"
        shutil.copyfile(template, variables)
        if secure:
            cmd += ["-global", "driver=cfi.pflash01,property=secure,value=on"]
        cmd += [
            "-drive",
            f"if=pflash,format=raw,unit=0,readonly=on,file={code}",
            "-drive",
            f"if=pflash,format=raw,unit=1,file={variables}",
        ]

    for index, disk in enumerate(cfg.disks):
        cmd += [
            "-drive",
            f"if=none,id=disk{index},file={disk},format=qcow2,cache=unsafe,discard=unmap",
            "-device",
            f"virtio-blk-pci,drive=disk{index}",
        ]
    if cfg.iso:
        cmd += [
            "-drive",
            f"if=none,id=cd0,file={cfg.iso},media=cdrom,readonly=on",
            "-device",
            "ide-cd,drive=cd0,bootindex=0",
        ]
    return cmd + cfg.extra_args


def wait_for(
    cfg: VMConfig,
    pattern: str,
    timeout_s: float,
    log_copy: Path | None = None,
) -> tuple[re.Match[str], float, str]:
    """Boot the VM and return the first serial line matching pattern.

    Returns the match, the seconds from QEMU start to the match and the whole
    serial output so far. The VM is killed afterwards.
    """
    regex = re.compile(pattern)
    with tempfile.TemporaryDirectory(prefix="klevix-vm-") as tmp:
        workdir = Path(tmp)
        serial_log = workdir / "serial.log"
        serial_log.touch()
        cmd = build_command(cfg, serial_log, workdir)
        started = time.monotonic()
        proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
        output = ""
        try:
            while True:
                output = serial_log.read_text(errors="replace")
                for line in output.splitlines():
                    match = regex.search(line)
                    if match:
                        return match, time.monotonic() - started, output
                if proc.poll() is not None:
                    err = proc.stderr.read() if proc.stderr else ""
                    raise VMError(f"QEMU exited with {proc.returncode} before the marker. {err.strip()}")
                if time.monotonic() - started > timeout_s:
                    raise VMError(f"timed out after {timeout_s:.0f} s waiting for {pattern!r}")
                time.sleep(0.5)
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait()
            if log_copy:
                log_copy.parent.mkdir(parents=True, exist_ok=True)
                log_copy.write_text(serial_log.read_text(errors="replace"))
