# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
"""Run commands and write files, with a log and a dry-run mode."""

from __future__ import annotations

import os
import shlex
import subprocess
from collections.abc import Callable
from pathlib import Path


class CommandError(RuntimeError):
    def __init__(self, cmd: list[str], code: int, output: str):
        self.cmd, self.code, self.output = cmd, code, output
        tail = "\n".join(output.strip().splitlines()[-15:])
        super().__init__(f"'{shlex.join(cmd)}' failed with exit code {code}\n{tail}")


class Runner:
    """Execute (or, in dry-run mode, only record) the installer's actions.

    Inputs such as passphrases are passed on stdin and never logged.
    """

    def __init__(self, log: Callable[[str], None], dry_run: bool = False):
        self.log = log
        self.dry_run = dry_run
        self.commands: list[list[str]] = []
        self.files: dict[str, str] = {}
        self.env = {**os.environ, "DEBIAN_FRONTEND": "noninteractive", "LC_ALL": "C.UTF-8"}

    def run(
        self,
        cmd: list[str],
        *,
        input: str | None = None,
        check: bool = True,
        env: dict[str, str] | None = None,
        quiet: bool = False,
    ) -> str:
        self.commands.append(cmd)
        if not quiet:
            self.log("$ " + shlex.join(cmd))
        if self.dry_run:
            return ""
        proc = subprocess.run(
            cmd,
            input=input,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            env={**self.env, **(env or {})},
        )
        if proc.stdout and not quiet:
            for line in proc.stdout.rstrip().splitlines()[-200:]:
                self.log("  " + line)
        if check and proc.returncode != 0:
            raise CommandError(cmd, proc.returncode, proc.stdout or "")
        return proc.stdout or ""

    def stream(self, cmd: list[str], on_line: Callable[[str], None]) -> None:
        """Run a long command and hand each output line to on_line (for progress)."""
        self.commands.append(cmd)
        self.log("$ " + shlex.join(cmd))
        if self.dry_run:
            return
        proc = subprocess.Popen(
            cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=self.env, bufsize=1
        )
        assert proc.stdout is not None
        tail: list[str] = []
        for line in proc.stdout:
            line = line.rstrip()
            tail = [*tail, line][-30:]
            on_line(line)
        if proc.wait() != 0:
            raise CommandError(cmd, proc.returncode, "\n".join(tail))

    def chroot(self, root: str, cmd: list[str], **kwargs) -> str:
        return self.run(["chroot", root, *cmd], **kwargs)

    def write(self, path: str | Path, content: str, mode: int = 0o644) -> None:
        path = Path(path)
        self.files[path.as_posix()] = content
        self.log(f"write {path}")
        if self.dry_run:
            return
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        os.chmod(path, mode)
