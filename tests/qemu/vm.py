# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Start QEMU, read its serial console and type into it."""

from __future__ import annotations

import os
import re
import shutil
import socket
import subprocess
import tempfile
import time
from dataclasses import dataclass, field
from pathlib import Path

OVMF = {
    # firmware: (code, vars template)
    "uefi": [("/usr/share/OVMF/OVMF_CODE_4M.fd", "/usr/share/OVMF/OVMF_VARS_4M.fd"),
             ("/usr/share/OVMF/OVMF_CODE.fd", "/usr/share/OVMF/OVMF_VARS.fd")],
    "uefi-secureboot": [("/usr/share/OVMF/OVMF_CODE_4M.secboot.fd", "/usr/share/OVMF/OVMF_VARS_4M.ms.fd")],
}  # fmt: skip


class VMError(RuntimeError):
    pass


@dataclass
class Drive:
    path: Path
    format: str = "qcow2"
    interface: str = "virtio"  # "virtio", "usb" or "cdrom"


@dataclass
class VMConfig:
    firmware: str = "uefi"  # "uefi", "uefi-secureboot" or "bios"
    memory_mb: int = 4096
    cpus: int = 2
    iso: Path | None = None
    disks: list[Path] = field(default_factory=list)
    drives: list[Drive] = field(default_factory=list)
    vars_file: Path | None = None  # keep UEFI variables across boots
    extra_args: list[str] = field(default_factory=list)


def kvm_available() -> bool:
    return os.access("/dev/kvm", os.R_OK | os.W_OK)


def find_ovmf(firmware: str) -> tuple[str, str]:
    for code, variables in OVMF[firmware]:
        if os.path.exists(code) and os.path.exists(variables):
            return code, variables
    raise VMError("OVMF firmware not found (install the ovmf package)")


class VM:
    """A running QEMU guest with its first serial port on a socket."""

    def __init__(self, cfg: VMConfig, log_copy: Path | None = None):
        self.cfg = cfg
        self.log_copy = log_copy
        self.output = ""
        self._pos = 0
        self._tmp = tempfile.TemporaryDirectory(prefix="klevix-vm-")
        self.workdir = Path(self._tmp.name)
        self.sock_path = self.workdir / "serial.sock"
        self.proc: subprocess.Popen | None = None
        self.sock: socket.socket | None = None
        self.started = 0.0

    def command(self) -> list[str]:
        qemu = shutil.which("qemu-system-x86_64")
        if not qemu:
            raise VMError("qemu-system-x86_64 not found")
        cfg = self.cfg
        cmd = [qemu, "-display", "none", "-no-reboot"]
        cmd += ["-enable-kvm", "-cpu", "host"] if kvm_available() else ["-cpu", "max"]
        machine = "q35,smm=on" if cfg.firmware == "uefi-secureboot" else "q35"
        cmd += ["-machine", machine, "-m", str(cfg.memory_mb), "-smp", str(cfg.cpus)]
        cmd += [
            "-chardev",
            f"socket,id=ser0,path={self.sock_path},server=on,wait=on",
            "-serial",
            "chardev:ser0",
        ]
        cmd += ["-monitor", "none", "-device", "qemu-xhci,id=xhci"]
        cmd += ["-netdev", "user,id=net0", "-device", "virtio-net-pci,netdev=net0"]

        if cfg.firmware.startswith("uefi"):
            code, template = find_ovmf(cfg.firmware)
            variables = cfg.vars_file or self.workdir / "OVMF_VARS.fd"
            if not variables.exists():
                shutil.copyfile(template, variables)
            if cfg.firmware == "uefi-secureboot":
                cmd += ["-global", "driver=cfi.pflash01,property=secure,value=on"]
            cmd += ["-drive", f"if=pflash,format=raw,unit=0,readonly=on,file={code}",
                    "-drive", f"if=pflash,format=raw,unit=1,file={variables}"]  # fmt: skip

        drives = [Drive(d) for d in cfg.disks] + list(cfg.drives)
        for i, drive in enumerate(drives):
            node = f"if=none,id=d{i},file={drive.path},format={drive.format},cache=unsafe"
            if drive.interface == "usb":
                cmd += ["-drive", node, "-device", f"usb-storage,bus=xhci.0,drive=d{i},removable=on"]
            else:
                cmd += ["-drive", node + ",discard=unmap", "-device", f"virtio-blk-pci,drive=d{i}"]
        if cfg.iso:
            cmd += ["-drive", f"if=none,id=cd0,file={cfg.iso},media=cdrom,readonly=on",
                    "-device", "ide-cd,drive=cd0,bootindex=0"]  # fmt: skip
        return cmd + cfg.extra_args

    def start(self) -> VM:
        self.proc = subprocess.Popen(
            self.command(), stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True
        )
        self.started = time.monotonic()
        deadline = time.monotonic() + 30
        while True:
            try:
                self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
                self.sock.connect(str(self.sock_path))
                break
            except OSError:
                self.sock.close()
                if self.proc.poll() is not None or time.monotonic() > deadline:
                    err = self.proc.stderr.read() if self.proc.stderr else ""
                    raise VMError(f"QEMU did not start: {err.strip()}") from None
                time.sleep(0.2)
        self.sock.settimeout(0.5)
        return self

    def _read(self) -> None:
        assert self.sock is not None
        try:
            data = self.sock.recv(65536)
        except TimeoutError:
            return
        except OSError:
            data = b""
        if data:
            self.output += data.decode(errors="replace").replace("\r", "")

    @property
    def elapsed(self) -> float:
        return time.monotonic() - self.started

    def expect(self, pattern: str, timeout: float) -> re.Match[str]:
        """Wait for the next serial output matching pattern (searching from the last match)."""
        regex = re.compile(pattern)
        deadline = time.monotonic() + timeout
        while True:
            match = regex.search(self.output, self._pos)
            if match:
                self._pos = match.end()
                return match
            if self.proc and self.proc.poll() is not None:
                self._read()
                match = regex.search(self.output, self._pos)
                if match:
                    self._pos = match.end()
                    return match
                raise VMError(f"the VM stopped (exit {self.proc.returncode}) before {pattern!r}")
            if time.monotonic() > deadline:
                raise VMError(f"timed out after {timeout:.0f} s waiting for {pattern!r}")
            self._read()

    def send(self, text: str) -> None:
        assert self.sock is not None
        self.sock.sendall(text.encode())

    def wait_exit(self, timeout: float) -> int:
        assert self.proc is not None
        deadline = time.monotonic() + timeout
        while self.proc.poll() is None:
            if time.monotonic() > deadline:
                raise VMError(f"the VM did not power off within {timeout:.0f} s")
            self._read()
        self._read()
        return self.proc.returncode

    def stop(self) -> None:
        if self.proc and self.proc.poll() is None:
            self.proc.kill()
            self.proc.wait()
        if self.sock:
            self.sock.close()
        if self.log_copy:
            self.log_copy.parent.mkdir(parents=True, exist_ok=True)
            self.log_copy.write_text(self.output)
        self._tmp.cleanup()

    def __enter__(self) -> VM:
        return self.start()

    def __exit__(self, *exc) -> None:
        self.stop()


def wait_for(cfg: VMConfig, pattern: str, timeout_s: float, log_copy: Path | None = None):
    """Boot, wait for one serial line matching pattern, stop the VM.

    Returns the match, the seconds from QEMU start to the match and the serial output.
    """
    with VM(cfg, log_copy) as vm:
        match = vm.expect(pattern, timeout_s)
        return match, vm.elapsed, vm.output
