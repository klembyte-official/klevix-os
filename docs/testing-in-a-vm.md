# Testing in a VM

Docker is only the build environment: it produces the ISO. Klevix itself is
tested by booting that ISO in a virtual machine (VirtualBox or QEMU), by hand
or by CI.

## QEMU (automated)

On Linux or in WSL2 with `qemu-system-x86` and `ovmf` installed:

```sh
make smoke
```

boots the ISO three times (BIOS, UEFI, UEFI with Secure Boot and Microsoft
keys enrolled) and waits for the installer to report ready on the serial
console. Serial logs land in `out/test/`.

## QEMU on Windows (manual)

Install QEMU for Windows (qemu.weilnetz.de), then from PowerShell in the repo:

```powershell
$iso = (Get-ChildItem out\iso\*.iso | Select-Object -First 1).FullName
& "C:\Program Files\qemu\qemu-img.exe" create -f qcow2 out\test.qcow2 40G
& "C:\Program Files\qemu\qemu-system-x86_64.exe" -accel whpx -m 4096 -smp 2 `
    -machine q35 -bios "C:\Program Files\qemu\share\edk2-x86_64-code.fd" `
    -drive file=out\test.qcow2,if=virtio -cdrom $iso -boot d `
    -device virtio-vga -display sdl
```

`-accel whpx` needs the Windows Hypervisor Platform feature; without it, drop
the flag (slow).

## VirtualBox

1. New VM: type Linux, version Debian (64-bit), 4096 MB RAM, 2 CPUs.
2. System → Motherboard: tick **Enable EFI** (leave it off to test BIOS boot).
3. Display: VMSVGA, 128 MB video memory.
4. Storage: a 40 GB VDI on the SATA controller, the ISO on the optical drive.
5. Start. The boot menu shows **Install Klevix** and boots it after 5 s.

VirtualBox's EFI does not do Secure Boot by default; use QEMU with
`OVMF_CODE_4M.secboot.fd` for that.

## What to expect per phase

| Phase | The ISO boots to |
| --- | --- |
| 1 | A text console with the Klevix banner and a root shell (installer placeholder) |
| 2 | The text installer |
| 4 | After installing: the Klevix desktop |
